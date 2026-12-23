//
//  BTTScreenLifecycleTracker.swift
//
//
//  Created by JP on 13/06/23.
//  Copyright © 2023 Blue Triangle. All rights reserved.
//


import Foundation


#if canImport(UIKit)
import UIKit
#endif

#if canImport(SwiftUI)
import SwiftUI
#endif

#if canImport(AppEventLogger)
import AppEventLogger
#endif

protocol BTScreenLifecycleTracker{
    func loadStarted(_ id : String, _ name : String, _ title : String)
    func loadFinish(_ id : String, _ name : String,_ title : String)
    func viewStart(_ id : String, _ name : String, _ title : String)
    func viewingEnd(_ id : String, _ name : String, _ title : String)
}

public class BTTScreenLifecycleTracker : BTScreenLifecycleTracker{
    private var btTimeActivityrMap = [String: TimerMapActivity]()
    private var enableLifecycleTracker = false
    private var screenType = ScreenType.UIKit
    private(set) var logger : Logging?
    private var startTimerPages = [String : (name: String, title: String)]()
    private let lock = NSLock()

    /// Last screen that loaded/appeared, used for errors raised while no timer is running.
    private static let lastPageLock = NSLock()
    typealias LastPage = (name: String, segment: String, pageType: String)
    private static var _lastPage: LastPage?
    /// When `_lastPage` appeared (ms since 1970).
    private static var _lastPageShownAt: Millisecond = 0
    static var lastPage: LastPage? { lastPageLock.sync { _lastPage } }

    /// When this process started (ms since 1970), saved with each page so a record is tied to its run.
    /// The process start, not `configure` time, so diagnostics from early in this run count as this run's.
    static let runStartedAt: Millisecond = processStartTime() ?? Date().timeIntervalSince1970.milliseconds

    private static func processStartTime() -> Millisecond? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        guard start.tv_sec > 0 else { return nil }
        return Millisecond(start.tv_sec) * 1000 + Millisecond(start.tv_usec) / 1000
    }

    /// The last screen the previous run saved, for next-launch MetricKit reports. Taken once per run and
    /// then deleted, so it can never be used by a later run. Records saved by older SDK versions are ignored.
    private static let previousRunLastPageRecord: [String]? = {
        let record = UserDefaultsUtility.getData(type: [String].self, forKey: .lastScreenPage)
        UserDefaultsUtility.removeData(key: .lastScreenPage)
        return record
    }()

    /// Takes the previous run's last-page record. Called at configure, before this run can save a page.
    static func beginRun() {
        _ = previousRunLastPageRecord
    }

    /// The previous run's last screen for a diagnostic whose payload covers `window` (ms since 1970), or nil.
    static func previousRunLastPage(within window: ClosedRange<Millisecond>) -> LastPage? {
        page(fromRecord: previousRunLastPageRecord, within: window, currentRunStartedAt: runStartedAt)
    }

    /// Reads a saved `[name, segment, pageType, savedAt, runStartedAt]` record. The page is used only when the
    /// diagnostic happened during that run: its window starts after that run started and ends before this run
    /// started, and the page was saved before the window ends. Otherwise - this run, an older run, a run that
    /// crashed before showing any screen, a 24-hour window spanning several runs, a malformed or older-format
    /// record - nil.
    static func page(fromRecord record: [String]?, within window: ClosedRange<Millisecond>,
                     currentRunStartedAt: Millisecond) -> LastPage? {
        guard let record, record.count == 5,
              let savedAt = Millisecond(record[3]), let runStartedAt = Millisecond(record[4]),
              runStartedAt > 0 else { return nil } // a corrupted value could overflow below
        let tolerance = PendingCrashRecordStore.crashTimeTolerance
        guard window.lowerBound >= runStartedAt - tolerance,
              window.upperBound <= currentRunStartedAt + tolerance,
              savedAt <= window.upperBound + tolerance else { return nil }
        return (record[0], record[1], record[2])
    }

    /// The latest page known, for a crash that can't be matched to its own page: the page the previous run
    /// saved, else this run's last screen, else the running timer's page. Nil if there is none.
    static func latestPage() -> LastPage? {
        latestPage(fromRecord: previousRunLastPageRecord, currentPage: lastPage
                   ?? BlueTriangle.recentTimer().map { ($0.getPageName(), $0.getTrafficSegment(), $0.page.pageType) })
    }

    static func latestPage(fromRecord record: [String]?, currentPage: LastPage?) -> LastPage? {
        guard let record, record.count == 5, !record[0].isEmpty else { return currentPage }
        return (record[0], record[1], record[2])
    }

    static func makeRecord(_ page: LastPage, savedAt: Millisecond, runStartedAt: Millisecond) -> [String] {
        [page.name, page.segment, page.pageType, String(savedAt), String(runStartedAt)]
    }

    /// Sets the current last page, in memory only. Returns true if it differs from the previous one, in which
    /// case its shown time is updated; the same screen loading/appearing again keeps the first shown time.
    @discardableResult
    static func updateLastPage(_ page: LastPage, shownAt: Millisecond = Date().timeIntervalSince1970.milliseconds) -> Bool {
        lastPageLock.sync {
            guard _lastPage.map({ $0 != page }) ?? true else { return false }
            _lastPage = page
            _lastPageShownAt = shownAt
            return true
        }
    }

    /// Saves the last page to disk. Only called when the app goes to the background or terminates, not on every
    /// screen change, so SwiftUI views appearing while scrolling cost no disk writes. A run that crashes in the
    /// foreground saves nothing, and its MetricKit report gets no page.
    static func saveLastPage() {
        beginRun() // take the previous run's record before overwriting it
        guard let (page, shownAt) = lastPageLock.sync({ _lastPage.map { ($0, _lastPageShownAt) } }) else { return }
        UserDefaults.standard.set(makeRecord(page, savedAt: shownAt, runStartedAt: runStartedAt),
                                  forKey: UserDefaultsUtility.UserDefaultKeys.lastScreenPage.rawValue)
    }

    /// Deletes the page saved on background once the app is back in the foreground: the user may move to
    /// another screen, and a crash there must not be reported with the screen saved earlier.
    static func clearSavedLastPage() {
        beginRun()
        UserDefaults.standard.removeObject(forKey: UserDefaultsUtility.UserDefaultKeys.lastScreenPage.rawValue)
    }

    internal init() {
        registerAppForegroundAndBackgroundNotification()
    }

    func setUpLogger(_ logger : Logging){
        lock.sync {
            self.logger = logger
        }
    }
    
    func setLifecycleTracker(_ enable : Bool){
        lock.sync {
            self.enableLifecycleTracker = enable
        }
    }
    
    func setUpScreenType(_ type : ScreenType){
        lock.sync {
            self.screenType = type
        }
    }
    
    func loadStarted(_ id: String, _ name: String, _ title : String = "") {
        self.manageTimer(name, id: id, type: .load, title: title)
    }
    
    func loadFinish(_ id: String, _ name: String, _ title : String = "") {
        self.manageTimer(name, id: id, type: .finish, title: title)
    }
    
    func viewStart(_ id: String, _ name: String, _ title : String = "") {
        self.manageTimer(name, id: id, type: .view, title: title)
    }
    
    func viewingEnd(_ id: String, _ name: String, _ title : String = "") {
        self.manageTimer(name, id: id, type: .disappear, title: title)
    }
    
    func manageTimer(_ pageName : String, id : String, type : TimerMapType, title : String = ""){
        lock.sync {
            guard self.enableLifecycleTracker else { return }

            if type == .disappear && btTimeActivityrMap[id] == nil { return }

            let timerActivity = getTimerActivity(pageName, id: id, pageTitle: title)
            btTimeActivityrMap[id] = timerActivity
            timerActivity.manageTimeFor(type: type)
            if type == .disappear{
                btTimeActivityrMap.removeValue(forKey: id)
            }
            else if (type == .load || type == .view){
                SignalHandler.setCurrentPageName(pageName)
                let traficSegment = BlueTriangle.trafficSegmentName == Constants.defaultTraficSegment ? Constants.SCREEN_TRACKING_TRAFFIC_SEGMENT : BlueTriangle.trafficSegmentName
                let pageType = BlueTriangle.pageType == Constants.defaultPageType ? Constants.SCREEN_TRACKING_PAGE_TYPE : BlueTriangle.pageType
                SignalHandler.setTraficSegment(traficSegment)
                SignalHandler.setPageType(pageType)
                Self.updateLastPage((pageName, traficSegment, pageType))
            }
        }
    }
    
    /// Records a JS-thread hang on the screen's running timer. Ignored if the screen isn't being
    /// tracked right now (e.g. while the app is in the background).
    func reportJSHang(id: String, durationMs: Millisecond) {
        lock.sync {
            guard enableLifecycleTracker, let timerActivity = btTimeActivityrMap[id] else { return }
            timerActivity.addJSHang(durationMs: durationMs)
        }
    }

    private func getTimerActivity(_ pageName : String, id : String, pageTitle : String = "") -> TimerMapActivity{
        if let btTimerActivity = btTimeActivityrMap[id] {
            btTimerActivity.setPageName(pageName,title: pageTitle)
            return btTimerActivity
        }else{
            let timerActivity = TimerMapActivity(pageName: pageName, screenType: self.screenType, logger: logger, pageTitle: pageTitle)
            return timerActivity
        }
    }
    
    private func registerAppForegroundAndBackgroundNotification() {
#if os(iOS)
        NotificationCenter.default.addObserver(self, selector: #selector(appMovedToBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appMovedToForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillTerminate), name: UIApplication.willTerminateNotification, object: nil)
#endif
    }
    
    private func stopActiveTimersWhenAppWentToBackground() {
        var items: [(key: String, page: String, title: String)] = []
        
        lock.sync {
            guard self.enableLifecycleTracker else { return }

            for (key, activity) in btTimeActivityrMap {
                let page = activity.getPageName()
                let title = activity.getTitleName()
                startTimerPages[key] = (page, title)
                items.append((key: key, page: page, title: title))
            }
        }
        
        for item in items {
            viewingEnd(item.key, item.page, item.title)
        }
        lock.sync {
            btTimeActivityrMap.removeAll()
        }

        logger?.info("Stop active timer when app went to background")
    }

    private func startInactiveTimersWhenAppCameToForeground() {
        var items: [(key: String, page: (name: String, title: String))] = []

        lock.sync {
            guard self.enableLifecycleTracker else { return }
            items = startTimerPages.map { ($0.key, $0.value) }
            startTimerPages.removeAll()
        }

        for (key, page) in items {
            viewStart(key, page.name, page.title)
        }

        logger?.info("Start active timer when app come to foreground")
    }
    
    @objc private func appMovedToBackground() {
        Self.saveLastPage()
        BlueTriangle.screenTracker?.stopActiveTimersWhenAppWentToBackground()
    }
    
    @objc private func appMovedToForeground() {
        Self.clearSavedLastPage()
        BlueTriangle.screenTracker?.startInactiveTimersWhenAppCameToForeground()
    }

    @objc private func appWillTerminate() {
        Self.saveLastPage()
    }
    
    func stop(){
#if os(iOS)
        NotificationCenter.default.removeObserver(self)
#endif
    }
}

enum TimerMapType {
  case load, finish, view, disappear
}

class TimerMapActivity {
    
    private let timer : BTTimer
    private let screenType : ScreenType
    private var loadTime : Millisecond?
    private var willViewTime : Millisecond?
    private var viewTime : Millisecond?
    private var disapearTime : Millisecond?
    private var confidenceRate : Int32? = 100
    private var confidenceMsg : String? = ""
    private(set) var logger : Logging?
    private let maxPGTMTime : Millisecond = 20_000
    
    init(pageName: String, screenType : ScreenType, logger : Logging?, pageTitle : String = "") {
        self.screenType = screenType
        self.logger = logger
        
        let trafficSegment = BlueTriangle.trafficSegmentName == Constants.defaultTraficSegment ? Constants.SCREEN_TRACKING_TRAFFIC_SEGMENT : BlueTriangle.trafficSegmentName
        let pageType = BlueTriangle.pageType == Constants.defaultPageType ? Constants.SCREEN_TRACKING_PAGE_TYPE : BlueTriangle.pageType
        
        if BlueTriangle.configuration.enableGrouping {
            BlueTriangle.groupTimer.startGroupIfNeeded(pageTitle.isEmpty ? pageName : pageTitle)
            self.timer = BlueTriangle.startTimer(page:Page(pageName: pageName, pageTitle: pageTitle, pageType: pageType, trafficSegment: trafficSegment), timerType: .custom, isGroupedTimer: true)
        } else {
            self.timer = BlueTriangle.startTimer(page:Page(pageName: pageName, pageType: pageType, trafficSegment: trafficSegment))
        }
        
        self.checkOutEvent(pageName)
    }
    
    func checkOutEvent(_ pageName : String) {
        Task {
            await BlueTriangle.checkoutEvent.onCheckoutEvent(ClassCheckoutEvent(name: pageName))
        }
    }
    
    func setPageName(_ pageName : String, title: String){
        if timer.isGroupTimer {
            self.timer.setPageName(pageName)
            self.timer.setPageTitle(title)
        }
    }
    
    func manageTimeFor(type: TimerMapType) {
        switch type {
        case .load:
            setLoadTime(timeInMillisecond)
        case .finish:
            if loadTime == nil { setLoadTime(timeInMillisecond) }
            setWillViewTime(timeInMillisecond)
        case .view:
            if loadTime == nil { setLoadTime(timeInMillisecond) }
            setViewTime(timeInMillisecond)
        case .disappear:
            evaluateConfidence()
            setDisappearTime(timeInMillisecond)
        }
    }
    
    private func setLoadTime(_ time : Millisecond){
        self.loadTime = time
        self.submitTimerOfType(.load)
        BlueTriangle.groupTimer.refreshGroupName()
    }
    
    private func setWillViewTime(_ time : Millisecond){
        self.willViewTime = time
        BlueTriangle.groupTimer.refreshGroupName()
    }
    
    private func setViewTime(_ time : Millisecond){
        self.viewTime = time
        self.submitTimerOfType(.view)
        BlueTriangle.groupTimer.refreshGroupName()
    }
    
    private func setDisappearTime(_ time : Millisecond){
        self.disapearTime = time
        self.submitTimerOfType(.disappear)
        BlueTriangle.groupTimer.refreshGroupName()
    }
    
    private func evaluateConfidence() {
        switch (loadTime, willViewTime, viewTime) {
        case let (_, willView?, nil):
            self.setViewTime(willView)
            confidenceRate = 50
            confidenceMsg = "viewDidAppear tracking information is missing."
            
        case let (load?, nil, view?):
            let timeGap = view - load
            if timeGap >= maxPGTMTime {
                confidenceRate = 50
                confidenceMsg = "viewDidLoad tracking correct information is missing."
            }else {
                confidenceRate = 100
                confidenceMsg = ""
            }
            
        case  let (load?, willView?, _):
            let timeGap = (willView - load)
            if timeGap >= maxPGTMTime {
                self.loadTime = willView
                confidenceRate = 50
                confidenceMsg = "viewDidLoad tracking correct information are missing."
            } else {
                confidenceRate = 100
                confidenceMsg = ""
            }
            
        case (nil, _, _):
            confidenceRate = 100
            confidenceMsg = ""
            
        default:
            confidenceRate = 0
            confidenceMsg = "Lifecycle tracking information are missing"
        }
    }

    /// Records a JS-thread hang on this screen's timer and, when grouped, on its group timer
    /// (whose report is the one sent for grouped screens).
    func addJSHang(durationMs: Millisecond) {
        timer.addJSHang(durationMs: durationMs)
        if timer.isGroupTimer {
            BlueTriangle.groupTimer.addJSHang(durationMs: durationMs, for: timer)
        }
    }

    func getPageName()-> String {
        return self.timer.getPageName()
    }
    
    func getTitleName()-> String {
        return self.timer.getPageTitle()
    }
    
    private func submitTimerOfType(_ type : TimerMapType) {
        if isGroupedANDAutoTracked {
            if type == .load {
                BlueTriangle.groupTimer.add(timer: timer)
            }
            if type == .view {
                if let viewTime = viewTime, let loadTime = loadTime {
                    self.updateTrackingTimer(loadTime: loadTime, viewTime: viewTime, disapearTime: timeInMillisecond)
                }
            } else {
                if let viewTime = viewTime, let loadTime = loadTime, let disapearTime = disapearTime {
                    self.updateTrackingTimer(loadTime: loadTime, viewTime: viewTime, disapearTime: disapearTime)
                    if timer.isGroupTimer {
                        timer.end()
                    } else {
                        //Submit timer when switch from non group to group
                        submitTimer()
                    }
                } else if type == .disappear {
                    timer.end()
                }
            }
        } else {
            if type == .disappear {
                submitTimer()
            }
        }
    }
    
    private func submitTimer() {
        if let viewTime = viewTime, let loadTime = loadTime, let disapearTime = disapearTime {
            self.updateTrackingTimer(loadTime: loadTime, viewTime: viewTime, disapearTime: disapearTime)
            BlueTriangle.endTimer(timer)
            let pageInfoMessage = "View tracker timer submited for screen :\(self.timer.getPageName())"
            self.logger?.info(pageInfoMessage)
        } else {
            self.timer.end()
        }
    }

    private func updateTrackingTimer(loadTime: Millisecond, viewTime: Millisecond, disapearTime: Millisecond) {
         //When "pgtm" is zero then fallback mechanism triggered that calculate performence time as screen time automatically. So to avoiding "pgtm" zero value setting default value 15 milliseconds.
         // Default "pgtm" should be minimum 0.01 sec (15 milliseconds). Because timer is not reflecting on dot chat bellow to that interval.
        let calculatedLoadTime = min(max(viewTime - loadTime, Constants.minPgTm), maxPGTMTime)
        let networkReport = timer.networkReport

        timer.pageTimeBuilder = {
            return calculatedLoadTime
        }
        
        let traficSegment = BlueTriangle.trafficSegmentName == Constants.defaultTraficSegment ? Constants.SCREEN_TRACKING_TRAFFIC_SEGMENT : BlueTriangle.trafficSegmentName
        timer.setTrafficSegment(traficSegment)
        timer.nativeAppProperties = NativeAppProperties(
            fullTime: disapearTime - loadTime,
            loadTime: calculatedLoadTime,
            loadStartTime: loadTime,
            loadEndTime: viewTime,
            maxMainThreadUsage: timer.performanceReport?.maxMainThreadTask.milliseconds ?? 0,
            screenType: self.screenType,
            offline: networkReport?.offline ?? 0,
            wifi: networkReport?.wifi ?? 0,
            cellular: networkReport?.cellular ?? 0,
            ethernet: networkReport?.ethernet ?? 0,
            other: networkReport?.other ?? 0,
            responsivenessMeta: timer.responsivenessReport?.metaJSON,
            responsivenessGrade: timer.responsivenessReport?.grade,
            confidenceRate: self.confidenceRate,
            confidenceMsg: self.confidenceMsg,
            netState: networkReport?.netState ?? "",
            netStateSource: networkReport?.netSource ?? ""
        )
    }
    
    private var isGroupedANDAutoTracked : Bool {
        BlueTriangle.configuration.enableGrouping
    }
    
    private var timeInMillisecond : Millisecond{
        Date().timeIntervalSince1970.milliseconds
    }
}
