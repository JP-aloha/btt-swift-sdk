//
//  MXCallStackTreeParsingTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

#if os(iOS)
import XCTest
@testable import BlueTriangle

final class MXCallStackTreeParsingTests: XCTestCase {
    /// Crash tree: root is the frame that was running, `subFrames` is one chain toward the caller.
    private let crashTreeJSON = """
    {"callStacks":[{"threadAttributed":true,"callStackRootFrames":[
      {"binaryName":"libsystem_kernel.dylib","binaryUUID":"K","address":1,"offsetIntoBinaryTextSegment":10,"subFrames":[
        {"binaryName":"MyApp","binaryUUID":"A","address":2,"offsetIntoBinaryTextSegment":20,"subFrames":[
          {"binaryName":"dyld","binaryUUID":"D","address":3,"offsetIntoBinaryTextSegment":30}]}]}]},
      {"threadAttributed":false,"callStackRootFrames":[
      {"binaryName":"libsystem_pthread.dylib","binaryUUID":"P","address":4,"offsetIntoBinaryTextSegment":40}]}]}
    """

    /// Sampled tree (hang / launch / CPU / disk): root is the thread entry point, children point inward,
    /// and `main` has two branches - the heavier one (15 samples) must win.
    private let sampledTreeJSON = """
    {"callStacks":[{"threadAttributed":true,"callStackRootFrames":[
      {"binaryName":"libsystem_pthread.dylib","binaryUUID":"P","address":1,"offsetIntoBinaryTextSegment":2743,"sampleCount":20,"subFrames":[
        {"binaryName":"MyApp","binaryUUID":"A","address":2,"offsetIntoBinaryTextSegment":100,"sampleCount":20,"subFrames":[
          {"binaryName":"UIKitCore","binaryUUID":"U","address":3,"offsetIntoBinaryTextSegment":300,"sampleCount":5},
          {"binaryName":"CoreFoundation","binaryUUID":"C","address":4,"offsetIntoBinaryTextSegment":400,"sampleCount":15,"subFrames":[
            {"binaryName":"libsystem_kernel.dylib","binaryUUID":"K","address":5,"offsetIntoBinaryTextSegment":500,"sampleCount":15}]}]}]}]}]}
    """

    private func tree(_ json: String) throws -> MXCallStackTreeJSON {
        try XCTUnwrap(MXCallStackTreeJSON.decode(from: Data(json.utf8)))
    }

    private func report(_ json: String, shape: MXCallStackTreeJSON.Shape) throws -> [String: Any] {
        let trace = try XCTUnwrap(tree(json).buildStructuredStackTrace(shape: shape))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(trace.utf8)) as? [String: Any])
    }

    private func stack(_ report: [String: Any], thread: Int = 0) throws -> [[String: Any]] {
        let threads = try XCTUnwrap(report["threads"] as? [[String: Any]])
        return try XCTUnwrap(threads[thread]["stack"] as? [[String: Any]])
    }

    // MARK: - Format

    func testMeta() throws {
        let meta = try XCTUnwrap(report(sampledTreeJSON, shape: .sampled)["meta"] as? [String: Any])
        XCTAssertEqual(meta["fVersion"] as? String, "1.0.0")
        XCTAssertEqual(meta["symbolType"] as? String, "ios-native")
    }

    func testThreadsKeepOrderNamesAndCrashedFlag() throws {
        let threads = try XCTUnwrap(report(crashTreeJSON, shape: .crash)["threads"] as? [[String: Any]])
        XCTAssertEqual(threads.map { $0["id"] as? String }, ["0", "1"])
        XCTAssertEqual(threads.map { $0["name"] as? String }, ["Main Thread", "Thread 1"])
        XCTAssertEqual(threads.map { $0["crashed"] as? Bool }, [true, false])
    }

    func testFLinePadsBinaryNameToColumn() throws {
        let json = """
        {"callStacks":[{"callStackRootFrames":[{"binaryName":"AppleMobileFileIntegrity_development","binaryUUID":"X","address":255,"offsetIntoBinaryTextSegment":7}]}]}
        """
        let fLine = try stack(report(json, shape: .crash))[0]["fLine"] as? String
        // Long names are not padded but still get one space before the address.
        XCTAssertEqual(fLine, "AppleMobileFileIntegrity_development 0x00000000000000ff AppleMobileFileIntegrity_development + 7")

        let short = try stack(report(crashTreeJSON, shape: .crash))[0]["fLine"] as? String
        XCTAssertEqual(short, "libsystem_kernel.dylib         0x0000000000000001 libsystem_kernel.dylib + 10")
    }

    func testMissingFieldsUseDefaultsAndEmptyBId() throws {
        let json = #"{"callStacks":[{"callStackRootFrames":[{}]}]}"#
        let frame = try stack(report(json, shape: .crash))[0]
        XCTAssertEqual(frame["fLine"] as? String, "???                            0x0000000000000000 ??? + 0")
        XCTAssertEqual(frame["bId"] as? String, "")
    }

    func testEmptyCallStacksReturnsNil() throws {
        XCTAssertNil(try tree(#"{"callStacks":[]}"#).buildStructuredStackTrace(shape: .sampled))
    }

    // MARK: - Crashed thread

    /// Crash on a background thread: thread 2 is the attributed one, thread 0 is not.
    private let backgroundCrashTreeJSON = """
    {"callStacks":[
      {"threadAttributed":false,"callStackRootFrames":[{"binaryName":"libsystem_kernel.dylib","binaryUUID":"T0","address":1,"offsetIntoBinaryTextSegment":1}]},
      {"callStackRootFrames":[{"binaryName":"libsystem_kernel.dylib","binaryUUID":"T1","address":2,"offsetIntoBinaryTextSegment":2}]},
      {"threadAttributed":true,"callStackRootFrames":[
        {"binaryName":"libsystem_c.dylib","binaryUUID":"C","address":3,"offsetIntoBinaryTextSegment":3,"subFrames":[
          {"binaryName":"MyApp","binaryUUID":"A","address":4,"offsetIntoBinaryTextSegment":4}]}]}]}
    """

    func testOnlyAttributedThreadIsCrashed() throws {
        let threads = try XCTUnwrap(report(backgroundCrashTreeJSON, shape: .crash)["threads"] as? [[String: Any]])
        XCTAssertEqual(threads.map { $0["crashed"] as? Bool }, [false, false, true])
        XCTAssertEqual(threads.map { $0["id"] as? String }, ["0", "1", "2"])
        XCTAssertEqual(threads.map { $0["name"] as? String }, ["Thread 0", "Thread 1", "Main Thread"])
        // The crashed thread keeps its own frames.
        XCTAssertEqual(try stack(report(backgroundCrashTreeJSON, shape: .crash), thread: 2).map { $0["bId"] as? String }, ["C", "A"])
    }

    func testEIdentifierComesFromCrashedThread() throws {
        let tree = try tree(backgroundCrashTreeJSON)
        XCTAssertEqual(tree.crashedThreadFrame(preferringBinaryNamed: "MyApp")?.binaryUUID, "A")
        XCTAssertEqual(tree.crashedThreadFrame(preferringBinaryNamed: "OtherApp")?.binaryUUID, "C")
    }

    func testNoAttributedThreadMeansNothingCrashed() throws {
        let json = """
        {"callStacks":[{"callStackRootFrames":[{"binaryName":"a","sampleCount":1}]},{"threadAttributed":false,"callStackRootFrames":[{"binaryName":"b","sampleCount":1}]}]}
        """
        let threads = try XCTUnwrap(report(json, shape: .sampled)["threads"] as? [[String: Any]])
        XCTAssertEqual(threads.map { $0["crashed"] as? Bool }, [false, false])
        XCTAssertEqual(threads.map { $0["name"] as? String }, ["Thread 0", "Thread 1"])
    }

    func testSampledAttributedThreadIsCrashed() throws {
        let threads = try XCTUnwrap(report(sampledTreeJSON, shape: .sampled)["threads"] as? [[String: Any]])
        XCTAssertEqual(threads.first?["crashed"] as? Bool, true)
        XCTAssertEqual(threads.first?["name"] as? String, "Main Thread")
    }

    func testTextFallbackMarksCrashedThread() throws {
        let text = try XCTUnwrap(tree(backgroundCrashTreeJSON).formattedStackTrace())
        XCTAssertTrue(text.contains("Thread 0:\n"))
        XCTAssertTrue(text.contains("Thread 1:\n"))
        XCTAssertTrue(text.contains("Thread 2 Crashed:\n"))
    }

    // MARK: - Missing data must not break the report

    func testMissingThreadAttributedIsNotCrashed() throws {
        let json = #"{"callStacks":[{"callStackRootFrames":[{"binaryName":"a"}]}]}"#
        for shape in [MXCallStackTreeJSON.Shape.crash, .sampled] {
            let threads = try XCTUnwrap(report(json, shape: shape)["threads"] as? [[String: Any]])
            XCTAssertEqual(threads[0]["crashed"] as? Bool, false)
            XCTAssertEqual(threads[0]["name"] as? String, "Thread 0")
        }
    }

    func testThreadWithoutRootFramesKeepsOtherThreads() throws {
        let json = """
        {"callStacks":[{"threadAttributed":true},{"callStackRootFrames":[{"binaryName":"b","binaryUUID":"B"}]}]}
        """
        for shape in [MXCallStackTreeJSON.Shape.crash, .sampled] {
            let threads = try XCTUnwrap(report(json, shape: shape)["threads"] as? [[String: Any]])
            XCTAssertEqual(threads.map { $0["crashed"] as? Bool }, [true, false])
            XCTAssertEqual(try stack(report(json, shape: shape), thread: 0).count, 0)
            XCTAssertEqual(try stack(report(json, shape: shape), thread: 1).map { $0["bId"] as? String }, ["B"])
        }
        // No frames on the crashed thread → no error location, but no crash either.
        XCTAssertNil(try tree(json).crashedThreadFrame(preferringBinaryNamed: "MyApp"))
        XCTAssertNil(try tree(json).crashedThreadFrame(preferringBinaryNamed: "MyApp", shape: .sampled))
    }

    func testEmptyRootFramesIsEmptyStack() throws {
        let json = #"{"callStacks":[{"threadAttributed":true,"callStackRootFrames":[]}]}"#
        XCTAssertEqual(try stack(report(json, shape: .sampled)).count, 0)
        XCTAssertEqual(try stack(report(json, shape: .crash)).count, 0)
    }

    func testMissingSampleCountsFollowsFirstChild() throws {
        let json = """
        {"callStacks":[{"callStackRootFrames":[{"binaryUUID":"R","subFrames":[{"binaryUUID":"X"},{"binaryUUID":"Y"}]}]}]}
        """
        XCTAssertEqual(try stack(report(json, shape: .sampled)).map { $0["bId"] as? String }, ["X", "R"])
    }

    func testUnknownKeysAreIgnored() throws {
        let json = """
        {"callStackPerThread":true,"extra":1,"callStacks":[{"threadAttributed":true,"newKey":"x",
          "callStackRootFrames":[{"binaryName":"a","binaryUUID":"A","address":1,"offsetIntoBinaryTextSegment":2,"futureField":[1,2]}]}]}
        """
        let frames = try stack(report(json, shape: .crash))
        XCTAssertEqual(frames.first?["fLine"] as? String, "a                              0x0000000000000001 a + 2")
    }

    func testMissingCallStacksFallsBack() {
        XCTAssertNil(MXCallStackTreeJSON.decode(from: Data("{}".utf8))?.buildStructuredStackTrace())
    }

    // MARK: - Crash shape (unchanged)

    func testCrashStackIsTopFirst() throws {
        let frames = try stack(report(crashTreeJSON, shape: .crash))
        XCTAssertEqual(frames.map { $0["bId"] as? String }, ["K", "A", "D"])
        XCTAssertEqual(frames.map { $0["i"] as? Int }, [0, 1, 2])
    }

    // MARK: - Sampled shape

    func testSampledStackIsHeaviestPathLeafFirst() throws {
        let frames = try stack(report(sampledTreeJSON, shape: .sampled))
        // Leaf first, thread entry last, light UIKitCore branch dropped.
        XCTAssertEqual(frames.map { $0["bId"] as? String }, ["K", "C", "A", "P"])
        XCTAssertEqual(frames.map { $0["i"] as? Int }, [0, 1, 2, 3])
    }

    func testSampledPicksHeaviestRoot() throws {
        let json = """
        {"callStacks":[{"callStackRootFrames":[
          {"binaryName":"light","binaryUUID":"L","sampleCount":2},
          {"binaryName":"heavy","binaryUUID":"H","sampleCount":9}]}]}
        """
        XCTAssertEqual(try stack(report(json, shape: .sampled)).map { $0["bId"] as? String }, ["H"])
    }

    // MARK: - eIdentifier

    func testSampledEIdentifierIsFirstAppFrameOfHeaviestPath() throws {
        let frame = try tree(sampledTreeJSON).crashedThreadFrame(preferringBinaryNamed: "MyApp", shape: .sampled)
        XCTAssertEqual(frame?.formattedCrashLocation(), "MyApp + 100")
    }

    func testSampledEIdentifierFallsBackToLeaf() throws {
        let frame = try tree(sampledTreeJSON).crashedThreadFrame(preferringBinaryNamed: "OtherApp", shape: .sampled)
        XCTAssertEqual(frame?.binaryUUID, "K")
    }

    /// iOS loads the app at a different address on every launch, so only the offset identifies the crash.
    func testSameCrashAtDifferentAddressesHasSameLocation() throws {
        func json(_ address: UInt64) -> String {
            """
            {"callStacks":[{"threadAttributed":true,"callStackRootFrames":[{"binaryName":"Example-SwiftUI","binaryUUID":"A","address":\(address),"offsetIntoBinaryTextSegment":99148}]}]}
            """
        }
        let locations = try [0x10217834c, 0x104ed434c].map {
            try tree(json($0)).crashedThreadFrame(preferringBinaryNamed: "Example-SwiftUI")?.formattedCrashLocation()
        }
        XCTAssertEqual(locations, ["Example-SwiftUI + 99148", "Example-SwiftUI + 99148"])
        // The stack trace keeps the address.
        XCTAssertEqual(try stack(report(json(0x10217834c), shape: .crash))[0]["fLine"] as? String,
                       "Example-SwiftUI                0x000000010217834c Example-SwiftUI + 99148")
    }

    func testCrashEIdentifierUnchanged() throws {
        let frame = try tree(crashTreeJSON).crashedThreadFrame(preferringBinaryNamed: "MyApp")
        XCTAssertEqual(frame?.binaryUUID, "A")
    }
}
#endif
