//
//  ReactNativeCallbackTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

import XCTest
@testable import BlueTriangle

final class ReactNativeCallbackTests: XCTestCase {

    override func setUp() {
        super.setUp()
        // No configuration left by an earlier test, so setting the callback replays nothing.
        BlueTriangle.resetConfigurationCallback()
    }

    override func tearDown() {
        BlueTriangle.setLogListener(nil)
        BlueTriangle.resetConfigurationCallback()
        super.tearDown()
    }

    // MARK: - Log listener

    func testLogListenerIsCalledOnMainQueue() {
        let logger = BTLogger(logger: SystemLoggerMock(), enableDebug: false)
        let delivered = expectation(description: "listener called")

        BlueTriangle.setLogListener { level, line in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(level, .error)
            XCTAssertTrue(line.hasSuffix("- boom"))
            delivered.fulfill()
        }

        DispatchQueue.global().async {
            logger.error("boom")
        }

        wait(for: [delivered], timeout: 2)
    }

    func testLogListenerIsNotCalledWhileLoggerHoldsALock() {
        let logger = BTLogger(logger: SystemLoggerMock(), enableDebug: false)
        let lock = NSLock()
        let delivered = expectation(description: "listener called")

        // A listener that takes the same lock the logging code holds must not deadlock.
        BlueTriangle.setLogListener { _, _ in
            lock.lock()
            lock.unlock()
            delivered.fulfill()
        }

        lock.lock()
        logger.info("inside lock")
        lock.unlock()

        wait(for: [delivered], timeout: 2)
    }

    // MARK: - onConfigurationChanged in disabled mode

    func testTrackingDisabledNotifiesWithTrackingOff() {
        let delivered = expectation(description: "configuration sent")
        delivered.assertForOverFulfill = false

        BlueTriangle.onConfigurationChanged = { config in
            XCTAssertTrue(Thread.isMainThread)
            // Another suite's SessionManager may send a tracking-on configuration meanwhile; ignore it.
            guard !config.enableAllTracking else { return }
            XCTAssertFalse(config.shouldNetworkCapture)
            XCTAssertFalse(config.shouldReportFatalErrors)
            XCTAssertFalse(config.shouldReportNonFatalErrors)
            delivered.fulfill()
        }

        BlueTriangle.notifyTrackingDisabled()

        wait(for: [delivered], timeout: 2)
    }

    func testCallbackSetAfterTrackingDisabledGetsDisabledConfiguration() {
        BlueTriangle.notifyTrackingDisabled()
        let delivered = expectation(description: "configuration replayed")
        delivered.assertForOverFulfill = false

        BlueTriangle.onConfigurationChanged = { config in
            // Another suite's SessionManager may send a tracking-on configuration meanwhile; ignore it.
            guard !config.enableAllTracking else { return }
            delivered.fulfill()
        }

        wait(for: [delivered], timeout: 2)
    }

    func testDisabledConfigurationUsesSdkSettings() {
        let delivered = expectation(description: "configuration sent")
        delivered.assertForOverFulfill = false

        BlueTriangle.onConfigurationChanged = { config in
            guard !config.enableAllTracking else { return }
            XCTAssertEqual(config.networkSampleRateSDK, BlueTriangle.configuration.networkSampleRate)
            XCTAssertEqual(config.enableScreenTracking, BlueTriangle.configuration.enableScreenTracking)
            XCTAssertEqual(config.configKey, BlueTriangle.configuration.configKey)
            delivered.fulfill()
        }

        BlueTriangle.notifyTrackingDisabled()

        wait(for: [delivered], timeout: 2)
    }
}
