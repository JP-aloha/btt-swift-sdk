//
//  BreadcrumbCollectorTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

import XCTest
@testable import BlueTriangle

final class BreadcrumbCollectorTests: XCTestCase {

    private var collector: BreadcrumbCollector!
    private let limit = Constants.Breadcrums.Default.crashHandlerLimit

    override func setUp() {
        super.setUp()
        collector = BreadcrumbCollector(logger: LoggerMock())
        collector.clear() // drop anything loaded from the shared disk store
    }

    override func tearDown() {
        collector.clear()
        collector = nil
        clearDisk() // even when a test throws before its own clean-up, no file is left for later tests
        super.tearDown()
    }

    private func request(_ index: Int, urlLength: Int = 20) -> NetworkRequestEvent {
        let path = String(repeating: "a", count: urlLength)
        return NetworkRequestEvent(timestamp: Millisecond(1_000 + index), url: "https://example.com/\(index)/\(path)?q=\"x\"",
                                   method: "get", statusCode: "200")
    }

    /// The URL as stored: cut to the breadcrumb value limit.
    private func storedURL(_ index: Int, urlLength: Int = 20) -> String {
        BreadcrumbKeys.url.limited(request(index, urlLength: urlLength).url)
    }


    private func objects(_ json: String) throws -> [[String: Any]] {
        let data = try XCTUnwrap(json.data(using: .utf8))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    }

    // MARK: - Full string (used in reports)

    func testEmptyCollectorGivesEmptyStrings() {
        XCTAssertEqual(collector.breadcrumbsString(), "")
    }

    func testFullStringHasOneFlattenedObjectPerBreadcrumb() throws {
        (0..<3).forEach { collector.collect(request($0)) }

        let items = try objects(collector.breadcrumbsString())
        XCTAssertEqual(items.count, 3)
        XCTAssertNil(items[0]["data"])
        XCTAssertEqual(items[0]["method"] as? String, "GET")
        XCTAssertEqual(items[0]["statusCode"] as? String, "200")
        XCTAssertEqual(items[2]["url"] as? String, request(2).url)
    }



    func testLongURLIsCutTo200CharactersFromTheEnd() throws {
        collector.collect(request(0))
        collector.collect(request(1, urlLength: limit))

        let expected = [request(0).url, storedURL(1, urlLength: limit)]
        XCTAssertEqual(expected[1].count, Constants.Breadcrums.Default.maxURLLength)
        XCTAssertTrue(expected[1].hasSuffix("..."))
        XCTAssertTrue(request(1, urlLength: limit).url.hasPrefix(String(expected[1].dropLast(3))))  // keeps the start, drops the end

        XCTAssertEqual(try objects(collector.breadcrumbsString()).compactMap { $0["url"] as? String }, expected)
    }

    func testOtherValuesAreCutTo100Characters() {
        let long = String(repeating: "x", count: 500)
        XCTAssertEqual(BreadcrumbKeys.className.limited(long), String(repeating: "x", count: 97) + "...")
        XCTAssertEqual(BreadcrumbKeys.method.limited(long).count, 100)
        XCTAssertEqual(BreadcrumbKeys.url.limited(long).count, 200)
        XCTAssertEqual(BreadcrumbKeys.className.limited("Home"), "Home")
        let exact = String(repeating: "y", count: 100)
        XCTAssertEqual(BreadcrumbKeys.className.limited(exact), exact)  // exactly at the limit: unchanged, no "..." 
    }

    func testLimitCountsBytesAndCutsBetweenWholeCharacters() {
        // One visible character made of thousands of bytes (stacked accents).
        let stacked = "x" + String(repeating: "\u{0301}", count: 5_000) + "tail"
        let cutStacked = BreadcrumbKeys.className.limited(stacked)
        XCTAssertLessThanOrEqual(cutStacked.utf8.count, Constants.Breadcrums.Default.maxValueLength)
        XCTAssertEqual(cutStacked, "...")   // the huge first character can't fit, so it is dropped whole

        // 4-byte emoji: 24 of them (96 bytes) + "..." fit in 100 bytes; no emoji is split.
        let emoji = String(repeating: "😀", count: 100)
        XCTAssertEqual(BreadcrumbKeys.className.limited(emoji), String(repeating: "😀", count: 24) + "...")
        XCTAssertLessThanOrEqual(BreadcrumbKeys.url.limited(emoji).utf8.count, Constants.Breadcrums.Default.maxURLLength)
    }

    func testShortValueIsNotChanged() throws {
        collector.collect(request(0))
        XCTAssertEqual(try objects(collector.breadcrumbsString()).first?["url"] as? String, request(0).url)
    }

    func testReportStringNeverGoesOverLimitAndKeepsNewest() throws {
        let capacity = Constants.Breadcrums.Default.capacity
        (0..<capacity).forEach { collector.collect(request($0, urlLength: 400)) }

        let full = collector.breadcrumbsString()
        XCTAssertLessThanOrEqual(full.utf8.count, limit)

        // Oldest first, with no gaps: the newest ones that fit.
        let urls = try objects(full).compactMap { $0["url"] as? String }
        XCTAssertGreaterThan(urls.count, 0)
        XCTAssertLessThan(urls.count, capacity)
        XCTAssertEqual(urls, (capacity - urls.count..<capacity).map { storedURL($0, urlLength: 400) })
    }

    // MARK: - Disk and merge (breadcrumbs keep only their flat JSON)

    func testSavedBreadcrumbsLoadBackTheSame() throws {
        (0..<3).forEach { collector.collect(request($0)) }
        let before = collector.breadcrumbsString()
        collector.saveBreadcrumbsToDisk()
        let written = expectation(for: NSPredicate { _, _ in BreadcrumbDiskStore().load()?.count == 3 }, evaluatedWith: nil)
        wait(for: [written], timeout: 5)

        let reloaded = BreadcrumbCollector(logger: LoggerMock())
        XCTAssertEqual(try objects(reloaded.breadcrumbsString()) as NSArray, try objects(before) as NSArray)
        clearDisk()
    }

    func testSaveIncludesEveryBreadcrumbQueuedBeforeIt() {
        (0..<500).forEach { collector.collect(request($0)) }
        collector.saveBreadcrumbsToDisk()   // runs after the 500 queued breadcrumbs

        let capacity = Constants.Breadcrums.Default.capacity
        let lastURL = storedURL(499)
        let written = expectation(for: NSPredicate { _, _ in
            guard let items = BreadcrumbDiskStore().load(), items.count == capacity,
                  let last = items.last,
                  let object = try? JSONSerialization.jsonObject(with: last) as? [String: Any]
            else { return false }
            return object["url"] as? String == lastURL   // the breadcrumb collected just before saving is included
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 5)
    }

    func testSaveDoesNotWaitForTheQueueButStillSavesEverything() {
        let count = 20_000
        (0..<count).forEach { collector.collect(request($0, urlLength: 150)) }

        let start = Date()
        collector.saveBreadcrumbsToDisk()
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.1, "the caller (main thread) must not wait for the queue")

        let lastURL = storedURL(count - 1, urlLength: 150)
        let written = expectation(for: NSPredicate { _, _ in
            guard let last = BreadcrumbDiskStore().load()?.last,
                  let object = try? JSONSerialization.jsonObject(with: last) as? [String: Any]
            else { return false }
            return object["url"] as? String == lastURL   // the save still ran after every queued breadcrumb
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 30)
    }

    func testOldNestedDiskFileStillLoads() throws {
        let nested: [String: Any] = ["type": "network.request", "timestamp": 1_000,
                                     "data": ["url": "https://example.com/old", "method": "GET"]]
        BreadcrumbDiskStore().save([try JSONSerialization.data(withJSONObject: nested)])

        let items = try objects(BreadcrumbCollector(logger: LoggerMock()).breadcrumbsString())
        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items[0]["data"])
        XCTAssertEqual(items[0]["url"] as? String, "https://example.com/old")
        XCTAssertEqual(items[0]["method"] as? String, "GET")
        clearDisk()
    }

    func testLongValuesInOldDiskFileAreCutWhenLoaded() throws {
        let longURL = "https://example.com/" + String(repeating: "u", count: 500)
        let longName = String(repeating: "n", count: 500)
        let nested: [String: Any] = ["type": "network.request", "timestamp": 1_000,
                                     "data": ["url": longURL, "className": longName, "method": "GET"]]
        BreadcrumbDiskStore().save([try JSONSerialization.data(withJSONObject: nested)])

        let item = try XCTUnwrap(try objects(BreadcrumbCollector(logger: LoggerMock()).breadcrumbsString()).first)
        XCTAssertEqual(item["url"] as? String, BreadcrumbKeys.url.limited(longURL))
        XCTAssertEqual((item["url"] as? String)?.count, Constants.Breadcrums.Default.maxURLLength)
        XCTAssertEqual(item["className"] as? String, String(repeating: "n", count: 97) + "...")
        XCTAssertEqual(item["method"] as? String, "GET")
        XCTAssertEqual(item["timestamp"] as? Int, 1_000)   // numbers are not touched
        clearDisk()
    }

    func testOversizedDiskFileIsTrimmedToCapacityWhenLoaded() throws {
        let capacity = Constants.Breadcrums.Default.capacity
        let items = try (0..<(capacity + 50)).map {
            try JSONSerialization.data(withJSONObject: ["type": "app.lifecycle", "timestamp": $0] as [String: Any])
        }
        BreadcrumbDiskStore().save(items)

        let loaded = try objects(BreadcrumbCollector(logger: LoggerMock()).breadcrumbsString())
        XCTAssertEqual(loaded.count, capacity)
        XCTAssertEqual(loaded.first?["timestamp"] as? Int, 50)   // the oldest 50 were dropped
        XCTAssertEqual(loaded.last?["timestamp"] as? Int, capacity + 49)
    }

    // MARK: - Concurrency

    func testCollectAndReadFromManyThreadsAtOnce() throws {
        let capacity = Constants.Breadcrums.Default.capacity
        DispatchQueue.concurrentPerform(iterations: 1_000) { index in
            collector.collect(request(index))
            if index % 25 == 0 {
                _ = collector.breadcrumbsString()
            }
        }

        // `sync` reads run after every queued breadcrumb, so all 1,000 have been handled here.
        let report = collector.breadcrumbsString()
        XCTAssertLessThanOrEqual(report.utf8.count, limit)
        let items = try objects(report)
        XCTAssertFalse(items.isEmpty)
        XCTAssertLessThanOrEqual(items.count, capacity)
    }

    // MARK: - Heavy load

    /// Values far bigger than the limits (like the URLs behind the original NSMallocException): every value
    /// is cut, and the report stays under the limit.
    func testHugeValuesUnderLoadAreAlwaysCut() throws {
        let hugeURL = "https://example.com/" + String(repeating: "u", count: 100_000)
        let hugeName = String(repeating: "n", count: 100_000)
        (0..<2_000).forEach { index in
            collector.collect(NetworkRequestEvent(timestamp: Millisecond(index), url: hugeURL + "\(index)", method: "get", statusCode: "200"))
            collector.collect(UILifecycleEvent(timestamp: Millisecond(index), event: "viewDidAppear", className: hugeName))
        }

        let report = collector.breadcrumbsString()
        XCTAssertLessThanOrEqual(report.utf8.count, limit)
        let items = try objects(report)
        XCTAssertFalse(items.isEmpty)
        for item in items {
            for (key, value) in item {
                guard let text = value as? String else { continue }
                let max = key == BreadcrumbKeys.url.rawValue ? Constants.Breadcrums.Default.maxURLLength : Constants.Breadcrums.Default.maxValueLength
                XCTAssertLessThanOrEqual(text.utf8.count, max, "\(key) not cut")
            }
        }
    }

    /// A big burst of every kind of breadcrumb from many threads while reports are read.
    func testBigMixedBurstFromManyThreads() throws {
        let capacity = Constants.Breadcrums.Default.capacity
        DispatchQueue.concurrentPerform(iterations: 10_000) { index in
            switch index % 4 {
            case 0: collector.collect(request(index, urlLength: 300))
            case 1: collector.collect(UILifecycleEvent(timestamp: Millisecond(index), event: "onAppear", className: "Screen\(index % 3)"))
            case 2: collector.collect(UserEvent(targetClass: "UIButton", targetId: "button\(index % 5)", action: "tap", x: 0.5, y: 0.5))
            default: collector.collect(AppLifecycleEvent(event: Constants.Breadcrums.AppLifeCycle.didBecomeActive))
            }
            if index % 100 == 0 {
                _ = collector.breadcrumbsString()
            }
        }

        let report = collector.breadcrumbsString()
        XCTAssertLessThanOrEqual(report.utf8.count, limit)
        let items = try objects(report)
        XCTAssertFalse(items.isEmpty)
        XCTAssertLessThanOrEqual(items.count, capacity)
    }

    /// The same SwiftUI screen appearing thousands of times keeps merging into few entries.
    func testThousandsOfRepeatedScreensStayMerged() throws {
        (0..<5_000).forEach {
            collector.collect(UILifecycleEvent(timestamp: Millisecond(10_000 + $0), event: "onAppear", className: "HomeView"))
        }

        let items = try objects(collector.breadcrumbsString())
        XCTAssertLessThanOrEqual(items.count, 10)
        let last = try XCTUnwrap(items.last?["className"] as? String)
        XCTAssertTrue(last.hasSuffix("HomeView SwiftUI View"), last)
    }

    func testRepeatedSwiftUIScreenMergesIntoOneWithCount() throws {
        (0..<5).forEach {
            collector.collect(UILifecycleEvent(timestamp: Millisecond(10_000 + $0), event: "onAppear", className: "HomeView"))
        }

        let items = try objects(collector.breadcrumbsString())
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0]["className"] as? String, "5 HomeView SwiftUI View")
        XCTAssertEqual(items[0]["timestamp"] as? Int, 10_004)
        XCTAssertNil(items[0]["data"])
    }

    private func clearDisk() {
        BreadcrumbDiskStore().save([])
    }
}
