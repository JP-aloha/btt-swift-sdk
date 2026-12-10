//
//  BreadcrumCollector.swift
//  blue-triangle
//
//  Created by Ashok Singh on 25/02/26.
//
import Foundation
#if canImport(AppEventLogger)
import AppEventLogger
#endif

// MARK: - Placeholder (event slot only for breadcrumbs loaded from disk)
private struct PlaceholderBreadcrumb: BreadcrumbEvent {
    var timestamp: Millisecond = 0
    var type: BreadcrumbType = .userEvent
    var data: [BreadcrumbKeys: String] = [:]
}

// MARK: - BreadcrumbCollector
final class BreadcrumbCollector {

    /// One breadcrumb. Only its two strings are kept: `fragment` (flat JSON, for reports and disk)
    /// and `escapedFragment` (for the native crash handler).
    private struct Entry {
        var event: any BreadcrumbEvent
        let key: String
        var count: Int
        var firstTimestamp: Millisecond
        var lastTimestamp: Millisecond
        let isMergeCandidate: Bool
        let fragment: String?
        let escapedFragment: String?

        init(event: any BreadcrumbEvent, fragment: String?, key: String, count: Int,
             firstTimestamp: Millisecond, lastTimestamp: Millisecond, isMergeCandidate: Bool) {
            self.event = event
            self.key = key
            self.count = count
            self.firstTimestamp = firstTimestamp
            self.lastTimestamp = lastTimestamp
            self.isMergeCandidate = isMergeCandidate
            self.fragment = fragment
            self.escapedFragment = fragment.map(BreadcrumbCollector.escaped)
        }
    }

    private let queue = DispatchQueue(label: "com.bluetriangle.breadcrumb.collector")
    private var crashStringNeedsUpdate = false
    private let crashHandlerLimit = Constants.Breadcrums.Default.crashHandlerLimit
    private static let swiftUIViewSuffix = " SwiftUI View"
    private var entries: [Entry] = []
    private let mergeWindow: Millisecond = 5000
    private let minOccurrencesBeforeCollapse = 5
    private let maxItems = Constants.Breadcrums.Default.capacity
    private let encoder = JSONEncoder()
    private let logger: Logging
    private let diskStore = BreadcrumbDiskStore()

    init(logger: Logging) {
        self.logger = logger
        loadFromDisk()
    }

    func collect(_ breadcrumb: any BreadcrumbEvent) {
        queue.async {
            guard let encoded = try? self.encoder.encode(breadcrumb),
                  let fragment = Self.flattenedJSON(from: encoded)
            else { return }
            self.captures(event: breadcrumb, fragment: fragment, key: Self.mergeKey(for: breadcrumb))
            self.crashStringNeedsUpdate = true
            // Runs after any breadcrumbs already queued, so a burst updates the crash handler once.
            self.queue.async {
                guard self.crashStringNeedsUpdate else { return }
                self.crashStringNeedsUpdate = false
                SignalHandler.setBreadcrumbs(self.makeString(\Entry.escapedFragment))
            }
        }
    }

    func breadrumbs() -> [any BreadcrumbEvent] {
        queue.sync { entries.map { $0.event } }
    }

    /// The breadcrumbs sent in reports (ANR, memory warning, network error, crash, MetricKit):
    /// the newest ones that fit the same limit as the crash handler.
    func breadcrumbsString() -> String {
        queue.sync { makeString(\Entry.fragment) }
    }

    func clear() {
        queue.sync {
            entries.removeAll()
        }
    }

    func saveBreadcrumbsToDisk() {
        queue.sync { diskStore.save(entries.compactMap { $0.fragment.map { Data($0.utf8) } }) }
    }

    private func loadFromDisk() {
        guard let items = diskStore.load() else { return }
        entries = items.enumerated().compactMap { index, jsonData in
            guard let fragment = Self.flattenedJSON(from: jsonData, limitingValues: true) else { return nil }
            return Entry(event: PlaceholderBreadcrumb(), fragment: fragment, key: "\(index)", count: 1, firstTimestamp: 0, lastTimestamp: 0, isMergeCandidate: false)
        }
        logger.debug("BlueTriangle:BreadcrumbCollector - Loaded \(self.entries.count) breadcrumbs from disk")
    }

    private func trimIfNeeded(relativeTo referenceTimestamp: Millisecond) {
        while true {
            let protectedIndices = protectedIndices(relativeTo: referenceTimestamp)
            guard entries.count - protectedIndices.count > maxItems else { break }
            guard let index = entries.indices.first(where: { !protectedIndices.contains($0) }) else { break }
            entries.remove(at: index)
        }
    }

    private func protectedIndices(relativeTo referenceTimestamp: Millisecond) -> Set<Int> {
        var groupedByKey: [String: [Int]] = [:]
        for (index, entry) in entries.enumerated() {
            guard entry.isMergeCandidate,
                  entry.count == 1,
                  referenceTimestamp - entry.firstTimestamp <= mergeWindow
            else { continue }
            groupedByKey[entry.key, default: []].append(index)
        }
        var protected = Set<Int>()
        for indices in groupedByKey.values where indices.count >= 2 {
            protected.formUnion(indices)
        }
        return protected
    }

    private static let swiftUILifecycleMethods: Set<String> = [
        Constants.Breadcrums.UILifeCycle.onAppear,
        Constants.Breadcrums.UILifeCycle.onDisappear
    ]

    private func captures(event: any BreadcrumbEvent, fragment: String, key: String) {
        if event.type == .userEvent,
           let last = entries.last,
           last.event.type == .userEvent,
           last.event.data[.targetClass] == event.data[.targetClass] {
            entries[entries.count - 1] = Entry(event: event, fragment: fragment, key: key, count: 1, firstTimestamp: event.timestamp, lastTimestamp: event.timestamp, isMergeCandidate: false)
            return
        }

        guard event.type == .uiLifecycle,
              let method = event.data[.event],
              Self.swiftUILifecycleMethods.contains(method) else {
            entries.append(Entry(event: event, fragment: fragment, key: key, count: 1, firstTimestamp: event.timestamp, lastTimestamp: event.timestamp, isMergeCandidate: false))
            self.trimIfNeeded(relativeTo: event.timestamp)
            return
        }

        // A group's window is fixed to `mergeWindow` from when it STARTED (firstTimestamp)
        let matchingIndices = entries.indices.filter {
            entries[$0].key == key && event.timestamp - entries[$0].firstTimestamp <= mergeWindow
        }

        // Derived from the entries actually still present — never a separately tracked
        // counter — so capacity trimming can never leave this out of sync with reality.
        let occurrence = matchingIndices.reduce(0) { $0 + entries[$1].count } + 1

        if occurrence >= minOccurrencesBeforeCollapse, let lastIndex = matchingIndices.last {
            let earliestTimestamp = matchingIndices.map { entries[$0].firstTimestamp }.min() ?? event.timestamp
            let baseFragment = entries[lastIndex].fragment ?? fragment
            for index in matchingIndices.reversed() {
                entries.remove(at: index)
            }
            let merged = Self.applyingCount(occurrence, timestamp: event.timestamp, to: baseFragment) ?? fragment
            entries.append(Entry(event: event, fragment: merged, key: key, count: occurrence, firstTimestamp: earliestTimestamp, lastTimestamp: event.timestamp, isMergeCandidate: true))
            self.trimIfNeeded(relativeTo: event.timestamp)
            return
        }
        entries.append(Entry(event: event, fragment: fragment, key: key, count: 1, firstTimestamp: event.timestamp, lastTimestamp: event.timestamp, isMergeCandidate: true))
        self.trimIfNeeded(relativeTo: event.timestamp)
    }

    private static func mergeKey(for breadcrumb: any BreadcrumbEvent) -> String {
        let sortedData = breadcrumb.data
            .sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.rawValue)=\($0.value)" }
            .joined(separator: "&")
        return "\(breadcrumb.type.rawValue)|\(sortedData)"
    }

    /// The flat breadcrumb JSON with its timestamp moved on and its class name showing the count.
    private static func applyingCount(_ count: Int, timestamp: Millisecond, to fragment: String) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(fragment.utf8)),
              var dict = obj as? [String: Any]
        else { return nil }

        dict[BreadcrumbKeys.timestamp.rawValue] = timestamp

        if let className = dict[BreadcrumbKeys.className.rawValue] as? String {
            let name = rawClassName(from: className)
            let label = count > 1 ? "\(count) \(name)\(swiftUIViewSuffix)" : name
            dict[BreadcrumbKeys.className.rawValue] = BreadcrumbKeys.className.limited(label)
        }

        guard JSONSerialization.isValidJSONObject(dict),
              let json = try? JSONSerialization.data(withJSONObject: dict)
        else { return nil }
        return String(data: json, encoding: .utf8)
    }

    private static func rawClassName(from value: String) -> String {
        var result = value
        if let range = result.range(of: #"^\d+ "#, options: .regularExpression) {
            result.removeSubrange(range)
        }
        if result.hasSuffix(swiftUIViewSuffix) {
            result.removeLast(swiftUIViewSuffix.count)
        }
        return result
    }

    /// The newest breadcrumbs that fit in `crashHandlerLimit`, oldest first, as one JSON array.
    /// Built in one allocation of the exact size. Call on `queue`.
    private func makeString(_ text: KeyPath<Entry, String?>) -> String {
        let fragments = entries.compactMap { $0[keyPath: text] }
        var start = fragments.endIndex
        var size = 1 // "]"
        while start > 0, size + fragments[start - 1].utf8.count + 1 <= crashHandlerLimit { // +1: "[" or ","
            start -= 1
            size += fragments[start].utf8.count + 1
        }
        guard start < fragments.endIndex else { return "" }
        var result = ""
        result.reserveCapacity(size)
        for fragment in fragments[start...] {
            result.append(result.isEmpty ? "[" : ",")
            result.append(fragment)
        }
        result.append("]")
        return result
    }

    /// The breadcrumb's JSON with its `data` keys moved to the top level (flat JSON stays as it is).
    /// With `limitingValues`, text values are also cut to their key's limit (see `BreadcrumbKeys.limited`).
    fileprivate static func flattenedJSON(from data: Data, limitingValues: Bool = false) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data),
              var dict = obj as? [String: Any]
        else { return nil }
        if let nested = dict.removeValue(forKey: BreadcrumbKeys.data.rawValue) as? [String: Any] {
            dict.merge(nested) { _, new in new }
        }
        if limitingValues {
            for (key, value) in dict {
                guard let text = value as? String else { continue }
                dict[key] = (BreadcrumbKeys(rawValue: key) ?? .data).limited(text)
            }
        }
        guard JSONSerialization.isValidJSONObject(dict),
              let json = try? JSONSerialization.data(withJSONObject: dict)
        else { return nil }
        return String(data: json, encoding: .utf8)
    }

    fileprivate static func escaped(_ json: String) -> String {
        json.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}

final class BreadcrumbDiskStore {
    private let queue = DispatchQueue(label: "com.bluetriangle.breadcrumb.diskstore")
    private static let fileURL: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("com.bluetriangle.breadcrumbs.bplist")
    }()

    func save(_ items: [Data]) {
        queue.sync {
            guard let data = try? PropertyListEncoder().encode(items) else { return }
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    func load() -> [Data]? {
        queue.sync {
            guard let data = try? Data(contentsOf: Self.fileURL) else { return nil }
            return try? PropertyListDecoder().decode([Data].self, from: data)
        }
    }
}
