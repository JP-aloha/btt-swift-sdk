//
//  LastPageRecordTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

import XCTest
@testable import BlueTriangle

final class LastPageRecordTests: XCTestCase {
    // The previous run started at 1_000_000 ms and saved "Checkout" at 1_020_000 ms; this run started at 2_000_000 ms.
    private let record = ["Checkout", "Segment", "Type", "1020000", "1000000"]
    private let currentRunStartedAt: Millisecond = 2_000_000

    private func page(_ record: [String]?, _ window: ClosedRange<Millisecond>) -> BTTScreenLifecycleTracker.LastPage? {
        BTTScreenLifecycleTracker.page(fromRecord: record, within: window, currentRunStartedAt: currentRunStartedAt)
    }

    func testCrashAfterPageWasShownInThatRunUsesPage() {
        // Crashed 20 s after the screen appeared; iOS 15+ windows sit tightly around the crash.
        let result = page(record, 1_040_000...1_040_000)
        XCTAssertEqual(result?.name, "Checkout")
        XCTAssertEqual(result?.segment, "Segment")
        XCTAssertEqual(result?.pageType, "Type")
    }

    func testLatestPageIsUsedWhenNothingMatches() {
        let current: BTTScreenLifecycleTracker.LastPage = ("Home", "Segment", "Type")
        // The previous run's saved page, whatever its times are.
        XCTAssertEqual(BTTScreenLifecycleTracker.latestPage(fromRecord: record, currentPage: current)?.name, "Checkout")
        // Nothing usable saved (e.g. the crash happened in the foreground): this run's last screen.
        XCTAssertEqual(BTTScreenLifecycleTracker.latestPage(fromRecord: nil, currentPage: current)?.name, "Home")
        XCTAssertEqual(BTTScreenLifecycleTracker.latestPage(fromRecord: ["Old"], currentPage: current)?.name, "Home")
        XCTAssertNil(BTTScreenLifecycleTracker.latestPage(fromRecord: nil, currentPage: nil))
    }

    func testCorruptedTimesAreIgnoredWithoutCrashing() {
        for value in [Millisecond.min, Millisecond.max] {
            XCTAssertNil(page(["Checkout", "Segment", "Type", "1020000", String(value)], 1_040_000...1_040_000))
        }
        XCTAssertNil(page(["Checkout", "Segment", "Type", String(Millisecond.max), "1000000"], 1_040_000...1_040_000))
    }

    func testDiagnosticBeforePageWasShownIsIgnored() {
        // e.g. a hang on an earlier screen; the saved page appeared after it.
        XCTAssertNil(page(record, 1_010_000...1_010_000))
    }

    func testDiagnosticFromAnOlderRunIsIgnored() {
        XCTAssertNil(page(record, 900_000...900_000))
    }

    func testDiagnosticFromThisRunIsIgnored() {
        // e.g. a slow launch of this run, reported before MetricKit was watching.
        XCTAssertNil(page(record, 2_000_500...2_001_500))
        XCTAssertNotNil(page(record, 1_999_000...2_001_000)) // within the 1 s tolerance
    }

    func testWindowSpanningSeveralRunsIsIgnored() {
        // iOS 14 delivers 24-hour payloads; the diagnostic may be from any run in that window.
        XCTAssertNil(page(record, 0...86_400_000))
    }

    func testToleranceOfOneSecond() {
        XCTAssertNotNil(page(["A", "S", "T", "1020000", "1000000"], 999_000...1_019_000))
        XCTAssertNil(page(["A", "S", "T", "1020000", "1000000"], 998_999...1_030_000))
        XCTAssertNil(page(["A", "S", "T", "1020000", "1000000"], 1_010_000...1_018_999))
    }

    func testOlderFormatAndMalformedRecordsAreIgnored() {
        XCTAssertNil(page(nil, 1_040_000...1_040_000))
        XCTAssertNil(page(["Cart", "S", "T"], 1_040_000...1_040_000))
        XCTAssertNil(page(["Cart", "S", "T", "1020000"], 1_040_000...1_040_000))
        XCTAssertNil(page(["Cart", "S", "T", "x", "1000000"], 1_040_000...1_040_000))
        XCTAssertNil(page(["Cart", "S", "T", "1020000", "x"], 1_040_000...1_040_000))
    }

    func testRecordRoundTrip() {
        let saved = BTTScreenLifecycleTracker.makeRecord(("Cart", "Seg", "Type"), savedAt: 1_020_000, runStartedAt: 1_000_000)
        XCTAssertEqual(saved, ["Cart", "Seg", "Type", "1020000", "1000000"])
        XCTAssertEqual(page(saved, 1_040_000...1_040_000)?.name, "Cart")
    }

    func testOnlyAChangedPageNeedsSaving() {
        XCTAssertTrue(BTTScreenLifecycleTracker.updateLastPage(("TestPageA-\(UUID())", "S", "T")))
        let page: BTTScreenLifecycleTracker.LastPage = ("TestPageB-\(UUID())", "S", "T")
        XCTAssertTrue(BTTScreenLifecycleTracker.updateLastPage(page))
        XCTAssertFalse(BTTScreenLifecycleTracker.updateLastPage(page)) // same screen loads/appears again
        XCTAssertTrue(BTTScreenLifecycleTracker.updateLastPage((page.name, "OtherSegment", "T")))
        XCTAssertEqual(BTTScreenLifecycleTracker.lastPage?.segment, "OtherSegment")
    }

    func testRunStartIsTheProcessStart() {
        // Set from the process start, so it is in the past and not far from now.
        let now = Date().timeIntervalSince1970.milliseconds
        XCTAssertLessThanOrEqual(BTTScreenLifecycleTracker.runStartedAt, now)
        XCTAssertGreaterThan(BTTScreenLifecycleTracker.runStartedAt, now - 24 * 3_600_000)
    }

    func testSavedOnBackgroundWithShownTimeAndClearedOnForeground() {
        let key = UserDefaultsUtility.UserDefaultKeys.lastScreenPage.rawValue
        let name = "TestPage-\(UUID())"
        BTTScreenLifecycleTracker.updateLastPage((name, "S", "T"), shownAt: 1_020_000)

        BTTScreenLifecycleTracker.saveLastPage()
        XCTAssertEqual(UserDefaults.standard.array(forKey: key) as? [String],
                       [name, "S", "T", "1020000", String(BTTScreenLifecycleTracker.runStartedAt)])

        BTTScreenLifecycleTracker.clearSavedLastPage()
        XCTAssertNil(UserDefaults.standard.array(forKey: key))
    }

    func testSameScreenAgainKeepsFirstShownTime() {
        let key = UserDefaultsUtility.UserDefaultKeys.lastScreenPage.rawValue
        let page: BTTScreenLifecycleTracker.LastPage = ("TestPage-\(UUID())", "S", "T")
        BTTScreenLifecycleTracker.updateLastPage(page, shownAt: 1_000)
        BTTScreenLifecycleTracker.updateLastPage(page, shownAt: 2_000)

        BTTScreenLifecycleTracker.saveLastPage()
        XCTAssertEqual((UserDefaults.standard.array(forKey: key) as? [String])?[3], "1000")
        BTTScreenLifecycleTracker.clearSavedLastPage()
    }
}
