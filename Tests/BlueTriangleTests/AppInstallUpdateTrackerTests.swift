//
//  AppInstallUpdateTrackerTests.swift
//  blue-triangle
//

import XCTest
@testable import BlueTriangle

final class AppInstallUpdateTrackerTests: XCTestCase {
    private let suiteName = "AppInstallUpdateTrackerTests"
    private let versionKey = "com.bluetriangle.app.version"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private func makeTracker() -> AppInstallUpdateTracker {
        let reporter = AppInstallReporter(using: { nil }, uploader: UploaderMock(), logger: LoggerMock())
        return AppInstallUpdateTracker(reporter, LoggerMock(), defaults)
    }

    private var currentVersion: String { Bundle.main.releaseVersionNumber ?? "0.0" }

    func testNoSavedVersionIsAnInstallHoweverLongAgoInstalled() {
        // The test host was installed long before this run; it still counts as an install.
        let tracker = makeTracker()
        XCTAssertEqual(defaults.string(forKey: versionKey), currentVersion)

        defaults.removeObject(forKey: versionKey)
        XCTAssertEqual(tracker.detect(), .firstInstall(version: currentVersion))
    }

    func testSavedSameVersionIsNormalLaunch() {
        let tracker = makeTracker()
        XCTAssertEqual(tracker.detect(), .normalLaunch(version: currentVersion))
    }

    func testSavedOlderVersionIsUpdate() {
        let tracker = makeTracker()
        defaults.set("0.0.0", forKey: versionKey)
        XCTAssertEqual(tracker.detect(), .update(oldVersion: "0.0.0", newVersion: currentVersion))
    }
}
