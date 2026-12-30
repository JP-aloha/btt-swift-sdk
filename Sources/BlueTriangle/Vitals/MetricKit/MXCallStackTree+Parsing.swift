//
//  MXCallStackTree+Parsing.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

#if os(iOS)
import Foundation

struct MXCallStackTreeJSON: Decodable {
    let callStacks: [CallStack]

    struct CallStack: Decodable {
        let threadAttributed: Bool?
        let callStackRootFrames: [Frame]

        enum CodingKeys: String, CodingKey {
            case threadAttributed, callStackRootFrames
        }

        /// A thread with no `callStackRootFrames` becomes an empty stack, so one bad thread
        /// doesn't fail decoding of the whole tree.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            threadAttributed = try container.decodeIfPresent(Bool.self, forKey: .threadAttributed)
            callStackRootFrames = try container.decodeIfPresent([Frame].self, forKey: .callStackRootFrames) ?? []
        }
    }

    struct Frame: Decodable {
        let binaryName: String?
        let binaryUUID: String?
        let address: UInt64?
        let offsetIntoBinaryTextSegment: Int?
        let sampleCount: Int?
        let subFrames: [Frame]?
    }

    /// How a diagnostic's call stack tree is laid out.
    enum Shape {
        case crash
        case sampled
    }
}

extension MXCallStackTreeJSON {
    static func decode(from data: Data) -> MXCallStackTreeJSON? {
        try? JSONDecoder().decode(MXCallStackTreeJSON.self, from: data)
    }


    func formattedStackTrace(shape: Shape = .crash) -> String? {
        guard !callStacks.isEmpty else { return nil }
        var lines = [String]()
        for (index, callStack) in callStacks.enumerated() {
            let attributed = callStack.threadAttributed == true ? " Crashed" : ""
            lines.append("Thread \(index)\(attributed):")
            let frames = callStack.stackFrames(shape: shape)
            for (frameIndex, frame) in frames.enumerated() {
                lines.append(frame.formattedFrameLine(index: frameIndex))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Walks from the deepest/actual crash frame outward toward its caller, and returns the first
    /// (deepest) frame in that chain that belongs to the app's own binary - not a system/framework
    /// frame, and not a later app frame further up the chain either.
    func crashedThreadFrame(preferringBinaryNamed appBinaryName: String?, shape: Shape = .crash) -> Frame? {
        let stack = callStacks.first(where: { $0.threadAttributed == true }) ?? callStacks.first
        if shape == .sampled {
            let frames = stack?.stackFrames(shape: .sampled) ?? []
            if let appBinaryName, let appFrame = frames.first(where: { $0.binaryName == appBinaryName }) {
                return appFrame
            }
            return frames.first
        }
        guard var frame = stack?.callStackRootFrames.first else { return nil }

        var chain = [frame]
        while let next = frame.subFrames?.first {
            chain.append(next)
            frame = next
        }

        if let appBinaryName, let appFrame = chain.first(where: { $0.binaryName == appBinaryName }) {
            return appFrame
        }
        return chain.first
    }
}

extension MXCallStackTreeJSON.Frame {
    /// Binary name and offset, for the message and `eIdentifier`. The address is left out because it changes
    /// on every launch, which would stop the same crash from being de-duplicated.
    func formattedCrashLocation() -> String {
        "\(binaryName ?? "???") + \(offsetIntoBinaryTextSegment ?? 0)"
    }
}

extension MXCallStackTreeJSON.CallStack {
    /// This thread's frames, top of stack (the frame that was running) first.
    func stackFrames(shape: MXCallStackTreeJSON.Shape) -> [MXCallStackTreeJSON.Frame] {
        switch shape {
        case .crash:
            return callStackRootFrames.flatMap { $0.flattenedDeepestFirst() }
        case .sampled:
            // Heaviest path: from the heaviest root, follow the child with the highest sampleCount
            // down to the leaf, then reverse so the leaf is first - the same order as crashes.
            guard var frame = callStackRootFrames.heaviest() else { return [] }
            var path = [frame]
            while let next = frame.subFrames?.heaviest() {
                path.append(next)
                frame = next
            }
            return path.reversed()
        }
    }
}

private extension Array where Element == MXCallStackTreeJSON.Frame {
    /// The frame with the highest `sampleCount` (missing counts as 0); the first one on a tie.
    func heaviest() -> MXCallStackTreeJSON.Frame? {
        self.max { ($0.sampleCount ?? 0) < ($1.sampleCount ?? 0) }
    }
}

private extension MXCallStackTreeJSON.Frame {
    /// `callStackRootFrames` is the crashed/current frame itself, and each frame's `subFrames` walks
    /// *outward* toward its caller, ending at thread entry (dyld/main) - so putting `self` first and
    /// recursing after is what puts the actual crash frame at index 0.
    func flattenedDeepestFirst() -> [MXCallStackTreeJSON.Frame] {
        [self] + (subFrames ?? []).flatMap { $0.flattenedDeepestFirst() }
    }

    func formattedFrameLine(index: Int) -> String {
        "\(index)   \(formattedFrameLineWithoutIndex())"
    }

    /// Same line, without the leading frame index - for the structured stack trace's `fLine`,
    /// where the index is already its own `i` field and repeating it would be redundant.
    func formattedFrameLineWithoutIndex() -> String {
        let name = binaryName ?? "???"
        let addressHex = String(format: "0x%016llx", address ?? 0)
        let offset = offsetIntoBinaryTextSegment ?? 0
        // Name padded to a fixed column, then always one space (like PLCrashReporter), so a long name
        // never runs into the address. Names up to 30 characters print exactly as in 3.16.x.
        return "\(name.paddedToColumn(binaryNameColumnWidth)) \(addressHex) \(name) + \(offset)"
    }
}

private let binaryNameColumnWidth = 30

private extension String {
    func paddedToColumn(_ width: Int) -> String {
        count >= width ? self : self + String(repeating: " ", count: width - count)
    }
}

// MARK: - Structured (JSON) stack trace, for all MetricKit diagnostics

/// Minimal, versioned shape (meta + per-thread frame stacks) so `stackTrace` can carry a parseable
/// JSON string instead of the flattened plain-text format `formattedStackTrace()` produces. Deliberately
/// carries only what isn't already available elsewhere in the payload or derivable from `fLine`
/// itself (binary name/address/offset are embedded in `fLine`'s text) - just enough to identify the
/// format (`fVersion`), the thread, and each frame's binary UUID for symbolication.
struct CrashStackTraceReport: Encodable {
    struct Meta: Encodable {
        let fVersion: String
        let symbolType: SymbolType
    }

    /// Which platform's frames the stack holds, so the server applies the matching symbolication.
    /// Values are shared with the Android and React Native SDKs.
    enum SymbolType: String, Encodable {
        case iosNative = "ios-native"
    }

    struct Frame: Encodable {
        let i: Int
        /// Always present - empty when MetricKit gives no binary UUID for the frame.
        let bId: String
        let fLine: String
    }

    struct Thread: Encodable {
        let id: String
        let name: String
        let crashed: Bool
        let stack: [Frame]
    }

    let meta: Meta
    let threads: [Thread]
}

private let stackTraceFormatVersion = "1.0.0"

extension MXCallStackTreeJSON {
    /// Builds the structured stack trace (same JSON for every MetricKit type) and returns it JSON-encoded as a string, or nil if there
    /// are no call stacks to report (matching `formattedStackTrace()`'s own nil-when-empty behavior).
    func buildStructuredStackTrace(shape: Shape = .crash) -> String? {
        guard !callStacks.isEmpty else { return nil }

        let threads: [CrashStackTraceReport.Thread] = callStacks.enumerated().map { index, callStack in
            let isCrashed = callStack.threadAttributed == true
            let frames = callStack.stackFrames(shape: shape)

            let stack: [CrashStackTraceReport.Frame] = frames.enumerated().map { frameIndex, frame in
                CrashStackTraceReport.Frame(
                    i: frameIndex,
                    bId: frame.binaryUUID ?? "",
                    fLine: frame.formattedFrameLineWithoutIndex())
            }

            return CrashStackTraceReport.Thread(
                id: "\(index)",
                name: isCrashed ? "Main Thread" : "Thread \(index)",
                crashed: isCrashed,
                stack: stack)
        }

        let report = CrashStackTraceReport(
            meta: .init(fVersion: stackTraceFormatVersion, symbolType: .iosNative),
            threads: threads)
        guard let data = try? JSONEncoder().encode(report),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return json
    }
}
#endif
