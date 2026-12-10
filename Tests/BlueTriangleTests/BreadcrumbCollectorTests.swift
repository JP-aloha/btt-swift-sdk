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

        let reloaded = BreadcrumbCollector(logger: LoggerMock())
        XCTAssertEqual(try objects(reloaded.breadcrumbsString()) as NSArray, try objects(before) as NSArray)
        clearDisk()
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
