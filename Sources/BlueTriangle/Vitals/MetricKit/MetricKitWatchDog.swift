//
//  MetricKitWatchDog.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

#if os(iOS)
import Foundation
import MetricKit

final class MetricKitWatchDog: NSObject {
    let session: SessionProvider
    let uploader: Uploading
    let logger: Logging
    let errorMetricStore = ErrorMetricStore()

    let measurementFormatter: MeasurementFormatter = {
        let formatter = MeasurementFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.unitOptions = .providedUnit
        return formatter
    }()

    private var startupTask: Task<Void, Error>?
    private(set) var observingSince: Date?

    /// Guards `isSubscribed` / `isStopped`: `start()`'s delayed task and
    /// `stop()` run on different queues.
    private let subscriptionLock = NSLock()
    private var isSubscribed = false
    private var isStopped = false

    init(session: @escaping SessionProvider, uploader: Uploading, logger: Logging) {
        self.session = session
        self.uploader = uploader
        self.logger = logger
    }

    func start() {
        PendingCrashRecordStore.removeExpiredCrashRecords()
        self.observingSince = Date()
        subscriptionLock.lock()
        isStopped = false
        subscriptionLock.unlock()
        self.startupTask = Task.delayed(byTimeInterval: Constants.startupDelay, priority: .utility) { [weak self] in
            defer { self?.startupTask = nil }
            guard let strongSelf = self else { return }
            strongSelf.subscribe()
        }
        logger.info("MetricKit Watch Dog started.")
    }

    func stop() {
        self.startupTask?.cancel()
        self.startupTask = nil

        subscriptionLock.lock()
        isStopped = true
        let wasSubscribed = isSubscribed
        isSubscribed = false
        subscriptionLock.unlock()

        // Only unsubscribe if we actually subscribed: remote config can turn
        // crash tracking off before the delayed `add` has run.
        if wasSubscribed {
            MXMetricManager.shared.remove(self)
        }
        logger.info("MetricKit Watch Dog stopped.")
    }

    private func subscribe() {
        subscriptionLock.lock()
        defer { subscriptionLock.unlock() }
        // `stop()` may have run while the startup delay was in flight.
        guard !isStopped, !isSubscribed else { return }
        MXMetricManager.shared.add(self)
        isSubscribed = true
    }

    // No `MXMetricManager.shared.remove(self)` in deinit: MetricKit removes
    // subscribers asynchronously on its own queue, so passing an object that
    // is being deallocated leaves it with a dangling pointer and crashes with
    // EXC_BAD_ACCESS in -[MXMetricManager removeSubscriber:]. MetricKit holds
    // subscribers weakly, so a released watchdog drops out on its own.
}

// MARK: - MXMetricManagerSubscriber
extension MetricKitWatchDog: MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXMetricPayload]) {
        // Periodic performance metrics (battery, CPU, disk, etc.) - not surfaced to Blue Triangle today.
    }

    @available(iOS 14.0, *)
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        logger.debug("MetricKit Watch Dog: \(payloads.count) diagnostic payload(s) delivered live.")
        processDiagnostics(payloads, isLive: true)
    }
}
#endif
