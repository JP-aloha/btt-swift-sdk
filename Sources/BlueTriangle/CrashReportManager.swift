//
//  CrashReportManager.swift
//
//  Created by Mathew Gacy on 10/31/21.
//  Copyright © 2021 Blue Triangle. All rights reserved.
//

import Foundation

final class CrashReportManager: CrashReportManaging {

    private let errorMetricStore = ErrorMetricStore()

    private let crashReportPersistence: CrashReportPersisting.Type

    private let logger: Logging

    private let uploader: Uploading

    private let session: SessionProvider

    private let intervalProvider: () -> TimeInterval

    /// Delays uploading a fatal error saved by `logFatalError()` until `session()` has a session to
    /// attach it to - mirrors the delay the old crash-report upload used, before that upload was
    /// replaced with MetricKit-correlation-only storage for real NSException/signal crashes.
    private var startupTask: Task<Void, Error>?

    init(
        crashReportPersistence: CrashReportPersisting.Type,
        logger: Logging,
        uploader: Uploading,
        session: @escaping SessionProvider,
        intervalProvider: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 }
    ) {
        self.crashReportPersistence = crashReportPersistence
        self.logger = logger
        self.uploader = uploader
        self.session = session
        self.intervalProvider = intervalProvider

        if let crashReport = crashReportPersistence.read() {
            PendingCrashRecordStore.append(PendingCrashRecord(sessionID: crashReport.sessionID,
                                                               pageName: crashReport.pageName,
                                                               trafficSegment: crashReport.segment,
                                                               pageType: crashReport.pageType,
                                                               breadcrumbs: crashReport.report.nativeApp.breadcrumbs,
                                                               crashTime: crashReport.report.time))
            crashReportPersistence.clear()
        }

        if let fatalReport = PendingCrashRecordStore.load(CrashReport.self, key: .pendingFatalErrorRecord) {
            self.startupTask = Task.delayed(byTimeInterval: Constants.startupDelay, priority: .utility) { [weak self] in
                defer { self?.startupTask = nil }
                self?.uploadFatalReport(fatalReport)
            }
        }
    }

    func stop(){
        self.startupTask?.cancel()
        self.startupTask = nil
        CrashReportPersistence.disableExaptionHandler()
        crashReportPersistence.clear()
    }

    private func uploadFatalReport(_ fatalReport: CrashReport) {
        // No session yet - leave the record in place for the next launch to retry rather than losing
        // it here.
        guard let session = session() else { return }
        var sessionCopy = session
        sessionCopy.sessionID = fatalReport.sessionID
        do {
            try upload(session: sessionCopy,
                      report: fatalReport.report,
                      pageName: fatalReport.pageName ?? BTTScreenLifecycleTracker.latestPage()?.name,
                      segment: fatalReport.segment ?? session.trafficSegmentName,
                      pageType: fatalReport.pageType ?? session.pageType,
                      event: BTTEvents.nativeAppCrash)
            PendingCrashRecordStore.remove(key: .pendingFatalErrorRecord)
        } catch {
            logger.error(error.localizedDescription)
        }
    }

    func logFatalError<E: Error>(
        _ error: E,
        stackTrace: String?,
        file: StaticString,
        function: StaticString,
        line: UInt
    ) {
        guard BlueTriangle.shouldReportFatalErrors else { return }

        let timer = BlueTriangle.recentTimer()
#if canImport(MetricKit) && os(iOS)
        let fatalErrorSignpost = SignpostLogger(category: "\(BlueTriangle.sessionID) + \(timer?.getPageName() ?? "Unknown")")
        fatalErrorSignpost.begin(name: Constants.externalFatalErrorSignpostName)
        fatalErrorSignpost.end(name: Constants.externalFatalErrorSignpostName)
#endif
        var nativeApp = CrashReportPersistence.nativeAppProperties()
        nativeApp.stackTrace = stackTrace
        nativeApp.eMeta = EMetaBuilder.build(source: .externalError, build: EMetaBuilder.currentBuild, arch: EMetaBuilder.currentArch)
        let crashReport = CrashReport(sessionID: BlueTriangle.sessionID,
                                      message: String(describing: error),
                                      pageName: timer?.getPageName() ?? BTTScreenLifecycleTracker.lastPage?.name,
                                      segment: timer?.getTrafficSegment() ?? BTTScreenLifecycleTracker.lastPage?.segment,
                                      pageType: timer?.page.pageType ?? BTTScreenLifecycleTracker.lastPage?.pageType,
                                      nativeApp: nativeApp,
                                      intervalProvider: intervalProvider())
        PendingCrashRecordStore.save(crashReport, key: .pendingFatalErrorRecord)
    }

    func uploadError<E: Error>(
        _ error: E,
        stackTrace: String?,
        file: StaticString,
        function: StaticString,
        line: UInt
    ) {
        guard let session = session() else {
            return
        }

        guard BlueTriangle.shouldReportNonFatalErrors else { return }

        do {
            let eMeta = EMetaBuilder.build(source: .externalError, build: EMetaBuilder.currentBuild, arch: EMetaBuilder.currentArch)
            if let timer = BlueTriangle.recentTimer() {
                timer.setEvent(BTTEvents.nativeAppCrash)
                let breadcrumbs = BlueTriangle.breadcrumbManager?.breadcrumbs()
                Task {
                    let message = String(describing: error)
                    await errorMetricStore.addError(id: timer.uuid, message: message, line: line, breadcrumbs: breadcrumbs, stackTrace: stackTrace, eMeta: eMeta)
                }
            } else {
                var nativeApp = NativeAppProperties.nstEmpty
                nativeApp.breadcrumbs = BlueTriangle.breadcrumbManager?.breadcrumbs()
                nativeApp.stackTrace = stackTrace
                nativeApp.eMeta = eMeta
                let report = ErrorReport(nativeApp: nativeApp, eTp: BT_ErrorType.NativeAppCrash.rawValue, error: error, line: line, time: intervalProvider().milliseconds)
                let event = BTTEvents.nativeAppCrash
                let lastPage = BTTScreenLifecycleTracker.lastPage
                try upload(session:session , report: report, pageName: lastPage?.name ?? event.defaultPageName, segment: lastPage?.segment ?? session.trafficSegmentName, pageType: lastPage?.pageType ?? session.pageType, event: event)
            }

        } catch {
            logger.error(error.localizedDescription)
        }
    }

    /// `startTime` is the PAGE's own nStart (`timer.startTime`), not when the error occurred - the
    /// report must carry the same nStart as the page's own beacon so the backend can correlate them.
    func uploadErrorForPage(pageName: String, uuid: UUID, segment : String, pageType : String, startTime: TimeInterval) {
        Task {
            do {
                guard let session = self.session(), let errorMetric = await self.errorMetricStore.flushError(id: uuid) else {
                    return
                }

                var nativeApp = NativeAppProperties.nstEmpty
                nativeApp.breadcrumbs = errorMetric.breadcrumbs
                nativeApp.stackTrace = errorMetric.stackTrace
                nativeApp.eMeta = errorMetric.eMeta
                let event = BTTEvents.nativeAppCrash
                let error = NSError(domain: "", code: 0, userInfo: [NSLocalizedDescriptionKey: errorMetric.message])
                let report = ErrorReport(nativeApp: nativeApp, eTp: BT_ErrorType.NativeAppCrash.rawValue, error: error , line: errorMetric.line, time: startTime.milliseconds, eCnt: errorMetric.eCount)
                let reportRequest = try makeErrorReportRequest(session: session,
                                                               report: report, pageName: pageName, segment: segment, pageType: pageType, event: event)
                uploader.send(request: reportRequest)
            } catch {
                self.logger.error(error.localizedDescription)
            }
        }
    }
}

// MARK: - Private
private extension CrashReportManager {
    func makeTimerRequest(session: Session, report: ErrorReport, pageName : String?, segment : String , pageType : String, event: BTTEvent) throws -> Request {
        let trafficSegment = !segment.isEmpty ? segment : session.trafficSegmentName
        let pageType = !pageType.isEmpty ? pageType :  session.pageType
        let page = Page(pageName: pageName ?? event.defaultPageName, pageType: pageType)
        let timer = PageTimeInterval(startTime: report.time, interactiveTime: 0, pageTime: Constants.minPgTm)
        var nativeProperty =  report.nativeApp.copy(.Regular)
        nativeProperty.breadcrumbs = nil
        nativeProperty.eventId = event.id
        let customMetrics = session.customVarriables(logger: logger)
        let model = TimerRequest(session: session,
                                 page: page,
                                 timer: timer,
                                 customMetrics: customMetrics,
                                 trafficSegmentName: trafficSegment,
                                 purchaseConfirmation: nil,
                                 performanceReport: nil,
                                 excluded: Constants.excludedValue,
                                 nativeAppProperties: nativeProperty,
                                 isErrorTimer: true)

        return try Request(method: .post,
                           url: Constants.timerEndpoint,
                           model: model)
    }

    func makeErrorReportRequest(session: Session, report: ErrorReport, pageName : String?, segment : String, pageType : String, event: BTTEvent) throws -> Request {
        let trafficSegment = !segment.isEmpty ? segment : session.trafficSegmentName
        let pageType = !pageType.isEmpty ? pageType :  session.pageType
        
        let params: [String: String] = [
            "siteID": session.siteID,
            "nStart": String(report.time),
            "pageName": pageName ?? event.defaultPageName,
            "txnName": trafficSegment,
            "sessionID": String(session.sessionID),
            "pgTm": String(Constants.minPgTm),
            "pageType": pageType,
            "wcd": String(session.wcd),
            "AB": session.abTestID,
            "DCTR": session.dataCenter,
            "CmpN": session.campaignName,
            "CmpM": session.campaignMedium,
            "CmpS": session.campaignSource,
            "os": Constants.os,
            "browser": Constants.browser,
            "browserVersion": Device.bvzn,
            "device": Constants.device
        ]

        return try Request(method: .post,
                           url: Constants.errorEndpoint,
                           parameters: params,
                           model: [report])
    }

    func upload(session: Session, report: ErrorReport, pageName : String?, segment : String, pageType : String, event: BTTEvent) throws {
        let timerRequest = try makeTimerRequest(session: session,
                                                report: report, pageName: pageName, segment : segment, pageType: pageType, event: event)
        uploader.send(request: timerRequest)

        let reportRequest = try makeErrorReportRequest(session: session,
                                                       report: report, pageName: pageName, segment : segment, pageType: pageType, event: event)
        uploader.send(request: reportRequest)
    }
}
