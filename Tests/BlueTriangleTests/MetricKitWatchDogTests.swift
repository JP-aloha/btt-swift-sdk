//
//  MetricKitWatchDogTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

#if os(iOS)
import XCTest
@testable import BlueTriangle

/// Regression: remote config turning crash tracking off calls `stop()` and then
/// releases the watchdog. Unsubscribing from MXMetricManager in `deinit` handed
/// MetricKit a pointer to an object being deallocated, which crashed with
/// EXC_BAD_ACCESS in -[MXMetricManager removeSubscriber:] a moment later.
final class MetricKitWatchDogTests: XCTestCase {
    private func makeWatchDog() -> MetricKitWatchDog {
        MetricKitWatchDog(session: { nil }, uploader: UploaderMock(), logger: LoggerMock())
    }

    /// Give MetricKit's serial queue time to run any pending add/remove blocks.
    private func drainMetricKitQueue(seconds: TimeInterval = 1) {
        let drained = expectation(description: "MetricKit queue drained")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { drained.fulfill() }
        wait(for: [drained], timeout: seconds + 5)
    }

    /// Crash tracking disabled before the delayed subscribe ran (the launch crash).
    func testStopAndReleaseBeforeSubscribingDoesNotCrash() {
        for _ in 0..<50 {
            var watchDog: MetricKitWatchDog? = makeWatchDog()
            watchDog?.start()
            watchDog?.stop()
            watchDog = nil
        }
        drainMetricKitQueue()
    }

    /// Crash tracking disabled after the watchdog subscribed.
    func testStopAndReleaseAfterSubscribingDoesNotCrash() {
        var watchDogs: [MetricKitWatchDog] = (0..<10).map { _ in makeWatchDog() }
        watchDogs.forEach { $0.start() }
        drainMetricKitQueue(seconds: Constants.startupDelay + 1)
        watchDogs.forEach { $0.stop() }
        watchDogs.removeAll()
        drainMetricKitQueue()
    }

    /// Released without `stop()` (e.g. SDK torn down): MetricKit holds
    /// subscribers weakly, so nothing should touch the freed object.
    func testReleaseWithoutStopDoesNotCrash() {
        var watchDog: MetricKitWatchDog? = makeWatchDog()
        watchDog?.start()
        drainMetricKitQueue(seconds: Constants.startupDelay + 1)
        watchDog = nil
        drainMetricKitQueue()
    }
}
#endif
