//
//  BlueTriangle.swift
//
//  Created by Mathew Gacy on 10/8/21.
//  Copyright © 2021 Blue Triangle. All rights reserved.
//

import Foundation
#if canImport(AppEventLogger)
import AppEventLogger
#endif

#if canImport(UIKit)
import UIKit
#endif

typealias SessionProvider = () -> Session?

/// The entry point for interacting with the Blue Triangle SDK.
@preconcurrency
final public class BlueTriangle: NSObject {
    
    internal static var groupTimer : BTTimerGroupManager = BTTimerGroupManager(logger: logger)
    internal static var configuration = BlueTriangleConfiguration()
    internal static let globleProperty = GlobalProperties()
    internal static let checkoutEvent = CheckoutEventReporter(logger: logger)
    
    private static var _sdkId: String = Constants.sdkProductIdentifier
    public static var sdkId: String {
        get { trackingLock.sync { _sdkId } }
        set { trackingLock.sync { _sdkId = newValue } }
    }

    private static var _sdkVersion: String = Version.number
    public static var sdkVersion: String {
        get { trackingLock.sync { _sdkVersion } }
        set { trackingLock.sync { _sdkVersion = newValue } }
    }

    private static var _screenTracker: BTTScreenLifecycleTracker?
    internal static var screenTracker: BTTScreenLifecycleTracker?{
        get {
            trackingLock.sync { _screenTracker }
        }
        set{
            trackingLock.sync { _screenTracker = newValue }
        }
    }
    private static var _networkStateMonitor: NetworkStateMonitorProtocol?
    internal static var networkStateMonitor: NetworkStateMonitorProtocol?{
        get {
            trackingLock.sync { _networkStateMonitor }
        }
        set{
            trackingLock.sync { _networkStateMonitor = newValue }
        }
    }
    
    private static var _appInstallUpdateTracker: AppInstallUpdateTracker?
    internal static var appInstallUpdateTracker: AppInstallUpdateTracker?{
        get {
            trackingLock.sync { _appInstallUpdateTracker }
        }
        set{
            trackingLock.sync { _appInstallUpdateTracker = newValue }
        }
    }
    
    private static var _appForceRestartTracker: AppForceRestartTracker?
    internal static var appForceRestartTracker: AppForceRestartTracker?{
        get {
            trackingLock.sync { _appForceRestartTracker }
        }
        set{
            trackingLock.sync { _appForceRestartTracker = newValue }
        }
    }
    
    private static var _breadcrumbManager: BreadcrumbManager?
    internal static var breadcrumbManager: BreadcrumbManager?{
        get {
            trackingLock.sync { _breadcrumbManager }
        }
        set{
            trackingLock.sync { _breadcrumbManager = newValue }
        }
    }
    
    private static var _appEventObserver: AppEventObserver?
    internal static var appEventObserver: AppEventObserver?{
        get {
            trackingLock.sync { _appEventObserver }
        }
        set{
            trackingLock.sync { _appEventObserver = newValue }
        }
    }
    
    private static var _nsExeptionReporter: CrashReportManaging?
    private static var nsExeptionReporter: CrashReportManaging?{
        get {
            trackingLock.sync { _nsExeptionReporter }
        }
        set{
            trackingLock.sync { _nsExeptionReporter = newValue }
        }
    }
    
    private static var _signalCrashReporter: BTSignalCrashReporter?
    internal static var signalCrashReporter: BTSignalCrashReporter?{
        get {
            trackingLock.sync { _signalCrashReporter }
        }
        set{
            trackingLock.sync { _signalCrashReporter = newValue }
        }
    }
    
    private static var _launchTimeReporter : LaunchTimeReporter?
    internal static var launchTimeReporter : LaunchTimeReporter?{
        get {
            trackingLock.sync { _launchTimeReporter }
        }
        set{
            trackingLock.sync { _launchTimeReporter = newValue }
        }
    }
    
    private static var _memoryWarningWatchDog : MemoryWarningWatchDog?
    internal static var memoryWarningWatchDog : MemoryWarningWatchDog?{
        get {
            trackingLock.sync { _memoryWarningWatchDog }
        }
        set{
            trackingLock.sync { _memoryWarningWatchDog = newValue }
        }
    }
    
    private static var _anrWatchDog : ANRWatchDog?
    internal static var anrWatchDog : ANRWatchDog?{
        get {
            trackingLock.sync { _anrWatchDog }
        }
        set{
            trackingLock.sync { _anrWatchDog = newValue }
        }
    }

    private static var _networkErrorWatchDog : NetworkErrorWatchDog?
    internal static var networkErrorWatchDog : NetworkErrorWatchDog?{
        get {
            trackingLock.sync { _networkErrorWatchDog }
        }
        set{
            trackingLock.sync { _networkErrorWatchDog = newValue }
        }
    }

#if os(iOS)
    private static var _metricKitWatchDog : MetricKitWatchDog?
    internal static var metricKitWatchDog : MetricKitWatchDog?{
        get {
            trackingLock.sync { _metricKitWatchDog }
        }
        set{
            trackingLock.sync { _metricKitWatchDog = newValue }
        }
    }
#endif
    
    private static var _sessionManager : SessionManagerProtocol?
    private static var sessionManager : SessionManagerProtocol?{
        get {
            trackingLock.sync { _sessionManager }
        }
        set{
            trackingLock.sync { _sessionManager = newValue }
        }
    }
    
    internal static var clarityConnector = ClaritySessionConnector(logger: logger)
   
    private static var _enableAllTracking: Bool = configRepo.isEnableAllTracking()
    internal static var enableAllTracking: Bool {
         get { enableAllTrackingLock.sync { return _enableAllTracking } }
         set { enableAllTrackingLock.sync { _enableAllTracking = newValue } }
     }
    
    private static let configRepo: BTTConfigurationRepo = {
        let config = BTTConfigurationRepo(BTTRemoteConfig.defaultConfig)
        return  config
    }()

    internal static let disableModeSessionManager : SessionManagerProtocol = {
        let configFetcher  =  BTTConfigurationFetcher(logger: logger)
        let configSyncer = BTTStoredConfigSyncer(configRepo: configRepo, logger: logger)
        let updater  =  BTTConfigurationUpdater(configFetcher: configFetcher, configRepo: configRepo, logger: logger)
        return DisableModeSessionManager(logger, configRepo, updater, configSyncer)
    }()
    
    internal static let enabledModeSessionManager : SessionManagerProtocol = {
        let configFetcher  =  BTTConfigurationFetcher(logger: logger)
        let configSyncer = BTTStoredConfigSyncer(configRepo: configRepo, logger: logger)
        let updater  =  BTTConfigurationUpdater(configFetcher: configFetcher, configRepo: configRepo, logger: logger)
        return SessionManager(logger, configRepo, updater, configSyncer)
    }()
    
    private static let lock = NSLock()
    private static let timerLock = NSLock()
    private static let groupCaptureLock = NSLock()
    private static let networkCaptureLock = NSLock()
    /// Taken while `SessionManager` holds its own lock (`update*`, `notifyConfigurationChanged`),
    /// so never read the session (`session()`, `sessionData()`) while holding it: that's the opposite order.
    private static let trackingLock = NSRecursiveLock()
    private static let crashAndMetricKitTrackingLock = NSLock()
    private static let enableAllTrackingLock = NSLock()
    private static let appInitializeLock = NSLock()
    private static var activeTimers = [BTTimer]()

    internal static func addActiveTimer(_ timer : BTTimer){
        timerLock.sync {
            activeTimers.append(timer)
        }
    }
    
    internal static func removeActiveTimer(_ timer : BTTimer){
        timerLock.sync {
            self.activeTimers.removeAll { $0.uuid == timer.uuid }
        }
    }
    
    internal static func recentTimer() -> BTTimer?{
        timerLock.sync {
            let timer = activeTimers.last
            return timer
        }
    }
    
    internal static func updateSession(_ session : SessionData){
    
        _session?.sessionID = session.sessionID
#if os(iOS)
        BTTWebViewTracker.updateSessionId(session.sessionID)
#endif
        SignalHandler.updateSessionID("\(session.sessionID)")
    }
    
    private static var _session: Session? = {
        configuration.makeSession()
    }()
    
    internal static func session() -> Session? {
        return _session
    }
    
    internal static func sessionData() -> SessionData? {
        return sessionManager?.getSessionData()
    }
    
    private static func makeCapturedRequestCollector() -> CapturedRequestCollecting? {
        if let _ = session(), shouldCaptureRequests {
            let collector = configuration.capturedRequestCollectorConfiguration.makeRequestCollector(
                logger: logger,
                networkCaptureConfiguration: .standard,
                requestBuilder: CapturedRequestBuilder.makeBuilder {self.session()},
                uploader: uploader)

            Task {
                await collector.configure()
            }
            return collector
        } else {
            return nil
        }
    }
    
    internal static func makeCapturedGroupRequestCollector() -> CapturedGroupRequestCollecting? {
        if let _ = session(), shouldCaptureRequests, configuration.enableGrouping {
            let groupCollector = configuration.capturedGroupRequestCollectorConfiguration.makeRequestCollector(
                logger: logger,
                networkCaptureConfiguration: .standard,
                requestBuilder: CapturedRequestBuilder.makeBuilder {self.session()},
                uploader: uploader)
            return groupCollector
        } else {
            return nil
        }
    }
    
    private static var logger: Logging = {
        configuration.makeLogger()
    }()

    private static var uploader: Uploading = {
        configuration.uploaderConfiguration.makeUploader(
            logger: logger,
            failureHandler: RequestFailureHandler(
                file: .requests,
                logger: logger))
    }()

    private static var timerFactory: (Page, BTTimer.TimerType, Bool) -> BTTimer = {
        configuration.timerConfiguration.makeTimerFactory(
            logger: logger,
            performanceMonitorFactory: configuration.makePerformanceMonitorFactory(),
            responsivenessTrackerFactory: configuration.makeResponsivenessTrackerFactory())
    }()

    private static var internalTimerFactory: () -> InternalTimer = {
        configuration.internalTimerConfiguration.makeTimerFactory(logger: logger)
    }()

    internal static var shouldCaptureRequests: Bool = {
        sessionData()?.shouldNetworkCapture ?? false
    }()

    internal static var shouldReportFatalErrors: Bool = {
        sessionManager?.savedSessionData()?.shouldReportFatalErrors ?? false
    }()

    internal static var shouldReportNonFatalErrors: Bool = {
        sessionManager?.savedSessionData()?.shouldReportNonFatalErrors ?? false
    }()

    /// A Boolean value indicating  whether the SDK has been successfully configured and initialized.
    ///
    /// - `true`: The SDK has been configured and is ready to function. This means
    ///           that all necessary setup steps have been completed.
    /// - `false`: The SDK has not been configured. In this state, the SDK will not
    ///            function correctly, including the ability to fetch updates for the
    ///            enable/disable state via the Remote Configuration Updater.
    ///
    private static var _initialized = false
    
    public static var initialized: Bool {
        get { appInitializeLock.sync { _initialized } }
        set { appInitializeLock.sync { _initialized = newValue } }
    }
    
    private static var _capturedRequestCollector: CapturedRequestCollecting? = {
        return makeCapturedRequestCollector()
    }()
    
    private static var _capturedGroupedViewRequestCollector: CapturedGroupRequestCollecting? = {
        return makeCapturedGroupRequestCollector()
    }()
    
    private static func getNetworkRequestCapture() -> CapturedRequestCollecting? {
        networkCaptureLock.sync {
            return _capturedRequestCollector
        }
    }
    
    private static func setNetworkRequestCapture(_ requestCapture :CapturedRequestCollecting?) {
        networkCaptureLock.sync {
            _capturedRequestCollector = requestCapture
        }
    }
    
    private static func setGroupRequestCapture(_ groupCapture :CapturedGroupRequestCollecting?) {
        groupCaptureLock.sync {
            _capturedGroupedViewRequestCollector = groupCapture
        }
    }
    
    internal static func getGroupRequestCapture() -> CapturedGroupRequestCollecting? {
        groupCaptureLock.sync {
            return _capturedGroupedViewRequestCollector
        }
    }
    
    //Cache components
    internal static var payloadCache : PayloadCacheProtocol = {
        PayloadCache.init(configuration.cacheMemoryLimit,
                          expiry: configuration.cacheExpiryDuration)
    }()
    
    
    /// Blue Triangle Technologies-assigned site ID.
    @objc public static var siteID: String {
        lock.sync { session()?.siteID ?? configuration.siteID }
    }

    /// Global User ID.
    @objc public static var globalUserID: Identifier {
        lock.sync { session()?.globalUserID ?? configuration.globalUserID }
    }

    /// Session ID.
    @objc public static var sessionID: Identifier {
        get {
            lock.sync { session()?.sessionID ??  Identifier()}
        }
    }

    /// Boolean value indicating whether user is a returning visitor.
    @objc public static var isReturningVisitor: Bool {
        get {
            lock.sync { session()?.isReturningVisitor ?? configuration.isReturningVisitor }
        }
        set {
            lock.sync {_session?.isReturningVisitor = newValue }
        }
    }
    
    /// Traffic segment.
    @objc public static var trafficSegmentName: String {
         get {
            lock.sync { session()?.trafficSegmentName ?? "" }
        }
        set {
            lock.sync { _session?.trafficSegmentName = newValue }
        }
    }
    
    /// page type
    @objc public static var pageType: String {
         get {
            lock.sync { session()?.pageType ?? "" }
        }
        set {
            lock.sync { _session?.pageType = newValue }
        }
    }

    /// A/B testing identifier.
    @available(*, deprecated, message: "Use `func setAbTestID:` instead.")
    public static var abTestID: String {
        get {
            lock.sync { globleProperty.getGlobalProperties().abTestID ?? configuration.abTestID}
        }
        set {
            lock.sync { globleProperty.updateAbTestID(newValue) }
        }
    }

    /// Legacy campaign name.
    @available(*, deprecated, message: "Use `campaignName` instead.")
    @objc public static var campaign: String? {
        get {
            lock.sync { session()?.campaign ?? "" }
        }
        set {
            lock.sync { _session?.campaign = newValue}
        }
    }

    /// Campaign medium.
    @available(*, deprecated, message: "Use `func setCampaignMedium:` instead.")
     public static var campaignMedium: String {
        get {
            lock.sync { globleProperty.getGlobalProperties().campaignMedium ?? ""}
        }
        set {
            lock.sync { globleProperty.updateCampaignMedium(newValue) }
        }
    }

    /// Campaign name.
    @available(*, deprecated, message: "Use `func setCampaignName:` instead.")
    public static var campaignName: String {
        get {
            lock.sync { globleProperty.getGlobalProperties().campaignName ?? "" }
        }
        set {
            lock.sync { globleProperty.updateCampaignName(newValue)}
        }
    }

    /// Campaign source.
    @available(*, deprecated, message: "Use `func setCampaignSource:` instead.")
    public static var campaignSource: String {
        get {
            lock.sync { globleProperty.getGlobalProperties().campaignSource ?? "" }
        }
        set {
            lock.sync { globleProperty.updateCampaignSource(newValue)}
        }
    }

    /// Data center.
    @available(*, deprecated, message: "Use `func setDataCenter:` instead.")
    public static var dataCenter: String {
        get {
            lock.sync { globleProperty.getGlobalProperties().dataCenter ?? "" }
        }
        set {
            lock.sync { globleProperty.updateDataCenter(newValue) }
        }
    }
    
    /// Sets the value for AbTestID.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The AbTestID value, or `nil` to reset.
    ///
    @objc(setAbTestID:)
    public static func setAbTestID(_ id: String?) {
        lock.sync { globleProperty.updateAbTestID(id) }
    }
    
    /// Sets the value for CampaignMedium.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The CampaignMedium value, or `nil` to reset.
    ///
    @objc(setCampaignMedium:)
    public static func setCampaignMedium(_ value: String?) {
        lock.sync { globleProperty.updateCampaignMedium(value) }
    }
    
    /// Sets the value for CampaignName.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The CampaignName value, or `nil` to reset.
    ///
    @objc(setCampaignName:)
    public static func setCampaignName(_ value: String?) {
        lock.sync { globleProperty.updateCampaignName(value)}
    }
    
    /// Sets the value for CampaignSource.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The CampaignSource value, or `nil` to reset.
    ///
    @objc(setCampaignSource:)
    public static func setCampaignSource(_ value: String?) {
        lock.sync { globleProperty.updateCampaignSource(value)}
    }

    /// Sets the value for DataCenter.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The DataCenter value, or `nil` to reset.
    ///
    @objc(setDataCenter:)
    public static func setDataCenter(_ value: String?) {
        lock.sync { globleProperty.updateDataCenter(value)}
    }
    
    /// Sets the value for Custom Category 1.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The custom category value, or `nil` to reset.
    ///
    @objc(setCustomCategory1:)
    public static func setCustomCategory1(_ value: String?) {
        lock.sync { globleProperty.updateCustomCategory1(value)}
    }
    
    /// Sets the value for Custom Category 2.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The custom category value, or `nil` to reset.
    ///
    @objc(setCustomCategory2:)
    public static func setCustomCategory2(_ value: String?) {
        lock.sync { globleProperty.updateCustomCategory2(value)}
    }
    
    /// Sets the value for Custom Category 3.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The custom category value, or `nil` to reset.
    ///
    @objc(setCustomCategory3:)
    public static func setCustomCategory3(_ value: String?) {
        lock.sync { globleProperty.updateCustomCategory3(value)}
    }
    
    /// Sets the value for Custom Category 4.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The custom category value, or `nil` to reset.
    ///
    @objc(setCustomCategory4:)
    public static func setCustomCategory4(_ value: String?) {
        lock.sync { globleProperty.updateCustomCategory4(value)}
    }
    
    /// Sets the value for Custom Category 5.
    ///
    /// This value is applied to all timers submitted after this call.
    /// The setting remains active until it is explicitly changed.
    ///
    /// Use `nil` to clear the current value.
    ///
    /// - Parameter value: The custom category value, or `nil` to reset.
    ///
    @objc(setCustomCategory5:)
    public static func setCustomCategory5(_ value: String?) {
        lock.sync { globleProperty.updateCustomCategory5(value)}
    }

    /// Custom metrics.
     private static var metrics: [String: AnyCodable] {
        get {
            lock.sync { session()?.metrics ?? [:] }
        }
        set {
            lock.sync {
                
                self._session?.metrics = (newValue.isEmpty ? nil : newValue)
                
            }
        }
    }
}

extension BlueTriangle {
    
    // Starts a session if it's not already started
    private static func startSession(){
        if _session == nil{
            _session = configuration.makeSession()
        }

        logger.info("BlueTriangle :: Session has started.")
    }
    
    // Ends the current session and logs the action
    private static func endSession(){
        _session = nil
        logger.info("BlueTriangle :: Session was ended due to SDK disable.")
    }
    
    // Starts HTTP network capture and updates capture requests
    private static func startHttpNetworkCapture(){
        self.updateCaptureRequests()
        logger.info("BlueTriangle :: HTTP network capture has started.")
    }
    
    // Stops HTTP network capture and clears captured requests
    private static func stopHttpNetworkCapture(){
        self.setNetworkRequestCapture(nil)
        logger.info("BlueTriangle :: HTTP network capture was stopped due to SDK disable.")
    }
    
    // Starts HTTP network capture and updates capture requests
    private static func startHttpGroupedChildCapture(){
        self.updateCaptureRequests()
        logger.info("BlueTriangle :: Grouped child view capture has started.")
    }
    
    // Stops HTTP network capture and clears captured requests
    private static func stopHttpGroupedChildCapture(){
        self.setGroupRequestCapture(nil)
        logger.info("BlueTriangle :: Grouped child view capture was stopped due to SDK disable.")
    }
    
    // Starts launch time collection and reporting if not already configured
    private static func startLaunchTime(){
        if launchTimeReporter == nil{
            configureLaunchTime(with: configuration.enableLaunchTime)
        }
        
        logger.info("BlueTriangle :: Launch time collection and reporting has started.")
    }
    
    // Stops launch time collection and reporting
    private static func stopLaunchTime(){
        launchTimeReporter?.stop()
        launchTimeReporter = nil
        
        logger.info("BlueTriangle :: Launch time collection and reporting were stopped due to SDK disable.")
    }
    
    private static func startCrashAndMetricKitTracking(){
        startCrashReporters()
#if os(iOS)
        startMetricKitTracking()
#endif
    }

    // Stops crash tracking for exceptions, signals, and MetricKit diagnostics
    private static func stopCrashAndMetricKitTracking(){
        stopCrashReporters()
#if os(iOS)
        stopMetricKitTracking()
#endif
    }

    // Starts the NSException/signal crash reporters - these only ever report fatal errors, so they're
    // controlled independently from MetricKit (which also reports non-fatal diagnostics).
    //
    // Always (re)constructs the reporters (idempotent - each only constructs once) so any
    // crash/fatal-error already persisted from a previous launch gets migrated into a
    // PendingCrashRecord and retried - that record was already sampled in when it was first saved,
    // so it's reportable regardless of the CURRENT session's fatalErrorSampleRate. Only the live
    // handlers (for catching a NEW crash in this session) are gated by `shouldReportFatalErrors`.
    private static func startCrashReporters(){
        if let crashConfig = configuration.crashTracking.configuration {
            DispatchQueue.global(qos: .utility).async {
                crashAndMetricKitTrackingLock.sync {
                    if nsExeptionReporter == nil{
                        configureCrashTracking(with: crashConfig)
                    }

                    if signalCrashReporter == nil{
                        configureSignalCrash(with: crashConfig, debugLog: configuration.enableDebugLogging)
                    }

                    if shouldReportFatalErrors {
                        CrashReportPersistence.configureCrashHandling(configuration: crashConfig)
                        SignalHandler.enableCrashTracking(withApp_version: Device.sdkVersion, debug_log: configuration.enableDebugLogging, bttSessionID: "\(sessionID)")
                    } else {
                        CrashReportPersistence.disableExaptionHandler()
                        SignalHandler.disableCrashTracking()
                    }
                }
            }
        }

        logger.info("BlueTriangle :: Crash tracking has started.")
    }

    private static func stopCrashReporters(){
        crashAndMetricKitTrackingLock.sync {
            nsExeptionReporter?.stop()
            nsExeptionReporter = nil
            signalCrashReporter?.stop()
            signalCrashReporter = nil
        }

        logger.info("BlueTriangle :: Crash tracking was stopped due to SDK disable.")
    }

#if os(iOS)
    // Starts MetricKit diagnostic tracking - reports both fatal (MXCrashDiagnostic) and non-fatal
    // (hang/cpuException/diskWriteException/slowLaunch) diagnostics, so it's only stopped when
    // neither category is trackable (see `updateMetricKitTrackingForSampling`).
    private static func startMetricKitTracking(){
        if let crashConfig = configuration.crashTracking.configuration {
            DispatchQueue.global(qos: .utility).async {
                crashAndMetricKitTrackingLock.sync {
                    if metricKitWatchDog == nil{
                        configureMetricKit(with: crashConfig)
                    }
                }
            }
        }

        logger.info("BlueTriangle :: MetricKit tracking has started.")
    }

    private static func stopMetricKitTracking(){
        crashAndMetricKitTrackingLock.sync {
            metricKitWatchDog?.stop()
            metricKitWatchDog = nil
        }

        logger.info("BlueTriangle :: MetricKit tracking was stopped.")
    }
#endif

    // Re-evaluates the NSException/signal crash reporters against the current fatal sampling state.
    // Always runs `startCrashReporters()` (never `stopCrashReporters()`, which fully tears the
    // reporters down and is reserved for crash tracking being disabled entirely) so a crash
    // persisted from a previous launch still gets migrated/retried even when this session's
    // `shouldReportFatalErrors` is now false - see `startCrashReporters()`. A no-op if crash tracking
    // itself is disabled.
    private static func updateCrashReportersForSampling(){
        guard configuration.crashTracking == .nsException else { return }
        startCrashReporters()
    }

#if os(iOS)
    // Starts/stops MetricKit based on whether this session is sampled in for either fatal or
    // non-fatal errors - it reports both categories, so it only stops when neither is. A no-op if
    // crash tracking itself is disabled.
    private static func updateMetricKitTrackingForSampling(){
        guard configuration.crashTracking == .nsException else { return }
        if shouldReportFatalErrors || shouldReportNonFatalErrors {
            startMetricKitTracking()
        } else {
            stopMetricKitTracking()
        }
    }
#endif
    
    // Starts memory warning tracking if not already configured
    private static func startMemoryWarning(){
        if memoryWarningWatchDog == nil{
            configureMemoryWarning(with: configuration.enableMemoryWarning)
        }
        
        logger.info("BlueTriangle :: Memory warning tracking has started.")
    }
    
    // Stops memory warning tracking
    private static func stopMemoryWarning(){
        memoryWarningWatchDog?.stop()
        memoryWarningWatchDog = nil

        logger.info("BlueTriangle :: Memory warning tracking was stopped due to SDK disable.")
    }

    // Starts ANR tracking if not already configured
    private static func startANR(){
        if anrWatchDog == nil{
            configureANRTracking(with: configuration.ANRMonitoring, enableStackTrace: configuration.ANRStackTrace,
                                 interval: configuration.ANRWarningTimeInterval)
        }
        
        logger.info("BlueTriangle :: ANR tracking has started.")
    }
    
    // Stops ANR tracking
    private static func stopANR(){
        anrWatchDog?.stop()
        anrWatchDog = nil

        logger.info("BlueTriangle :: ANR tracking was stopped due to SDK disable.")
    }

    // Starts network error tracking if not already configured - gated purely by
    // `shouldReportNonFatalErrors` (see `updateNonFatalErrorReportingFlags()`), no separate enable flag.
    private static func startNetworkErrorWatchDog(){
        if networkErrorWatchDog == nil{
            configureNetworkErrorWatchDog()
        }

        logger.info("BlueTriangle :: Network error tracking has started.")
    }

    // Stops network error tracking
    private static func stopNetworkErrorWatchDog(){
        networkErrorWatchDog = nil

        logger.info("BlueTriangle :: Network error tracking was stopped.")
    }

    // Starts screen tracking if not already configured
    
    private static func setUpSwizzling(){
#if os(iOS)
        setUpAppSwizzling()
        logger.info("BlueTriangle :: Swizzling has done.")
#endif
    }
    
    private static func startScreenTracking(){
        if screenTracker == nil{
            configureScreenTracking(with: configuration.enableScreenTracking)
        }
        
        logger.info("BlueTriangle :: Screen tracking has started.")
    }
    
    // Stops screen tracking
    private static func stopScreenTracking(){
        screenTracker?.stop()
        screenTracker = nil
        logger.info("BlueTriangle :: Screen tracking was stopped due to SDK disable.")
    }
    
    // Starts network state tracking if not already configured
    private static func startNetworkStatus(){
        if networkStateMonitor == nil{
            configureMonitoringNetworkState(with: configuration.enableTrackingNetworkState)
        }
        
        logger.info("BlueTriangle :: Network state tracking has started.")
    }

    // Stops network state tracking
    private static func stopNetworkStatus(){
        networkStateMonitor?.stop()
        networkStateMonitor = nil
        
        logger.info("BlueTriangle :: Network state tracking was stopped due to SDK disable.")
    }
    
    private static func startBreadcrumbs(){
        if breadcrumbManager == nil{
            configureBreadcumbs()
        }
        logger.info("BlueTriangle :: Breadcrumbs tracking has started.")
    }
    
    private static func stopBreadcrumbs(){
        breadcrumbManager = nil
        logger.info("BlueTriangle :: Breadcrumds tracking has stopped.")
    }
    
    private static func startAppInstallUpdateTracker(){
        if appInstallUpdateTracker == nil {
            configureAppInstallUpdateTracker()
        }
        logger.info("BlueTriangle :: AppInstall tracking has started.")
    }
    
    private static func stopAppInstallUpdateTracker(){
        appInstallUpdateTracker = nil
        logger.info("BlueTriangle :: AppInstall tracking has stopped.")
    }
    
    private static func startAppForceRestartTracker(){
        if appForceRestartTracker == nil {
            configureAppForceRestartTracker()
        }
        logger.info("BlueTriangle :: AppForceRestart tracking has started.")
    }
    
    private static func stopAppForceRestartTracker(){
        appForceRestartTracker = nil
        logger.info("BlueTriangle :: AppForceRestart tracking has stopped.")
    }
    
    private static func clearAllCache(){
        do{
            let payloadCache = BlueTriangle.payloadCache
            self._session?.metrics = [:]
            try payloadCache.deleteAll()
        }catch{
            logger.info("BlueTriangle :: Fail to clear cache \(error).")
        }
    }
}

// MARK: - Configuration
extension BlueTriangle {

    /// `configure` is a one-time configuration function to set session-level properties.
    /// - Parameter configure: A closure that enables mutation of the Blue Triangle SDK configuration.
    @objc
    public static func configure(_ configure: (BlueTriangleConfiguration) -> Void) {
        lock.sync {
            configure(configuration)
        }

        BTTScreenLifecycleTracker.beginRun()
        self.applyAllTrackerState()
        
        lock.sync {
            initialized.toggle()
        }
    }
    
    /// Applies the appropriate tracker state based on the current configuration.
    ///
    /// This method ensures that all SDK trackers are either started or stopped,
    /// depending on the `enableAllTracking` flag.
    ///
    /// - Behavior:
    ///   - If `enableAllTracking` is true, all trackers are started to enable SDK functionality.
    ///   - If `enableAllTracking` is false, all trackers are stopped to disable SDK functionality,
    ///     except for the Remote Configuration Updater, which remains active.
    ///
    ///
    internal static func applyAllTrackerState() {
        lock.sync {
            self.configureSessionManager(forModeWithExpiry: configuration.sessionExpiryDuration)
            
            if self.enableAllTracking {
                self.startAllTrackers()
            }
            else{
                self.stopAllTrackers()
            }
        }
    }
    
    /// Starts all trackers to enable the full functionality of the SDK.
    ///
    /// This method is responsible for initializing and activating all tracking mechanisms
    /// provided by the SDK. These include screen tracking, ANR detection, crash reporting,
    /// memory warning observation, network activity monitoring, launch time tracking, and more.
    ///
    /// - Note: This method is called when `enableAllTracking` is true, indicating that
    ///         the SDK should be fully operational.
    ///
    private static func startAllTrackers() {
        
        logger.info("BlueTriangle :: SDK is in enabled mode.")

        self.startSession()

#if os(iOS)
        // WebView session stitching is a separate, independently-documented feature from
        // automatic screen tracking - its logger must not depend on `enableScreenTracking`,
        // otherwise disabling screen tracking silently drops every stitching diagnostic message.
        BTTWebViewTracker.logger = logger
#endif

        if  BlueTriangle.configuration.enableScreenTracking {
            self.setUpSwizzling()
        }
        
        if  BlueTriangle.configuration.enableBreadcrumbs {
            self.startBreadcrumbs()
        }
        
        self.startHttpNetworkCapture()
        self.startHttpGroupedChildCapture()
        
        if  BlueTriangle.configuration.enableScreenTracking {
            self.startScreenTracking()
        }
        
        if  BlueTriangle.configuration.enableAppInstall {
            self.startAppInstallUpdateTracker()
        }
        
        self.updateFatalErrorReportingFlags()
        self.updateNonFatalErrorReportingFlags()

        if BlueTriangle.configuration.enableTrackingNetworkState {
            self.startNetworkStatus()
        }

        if BlueTriangle.configuration.enableLaunchTime {
            self.startLaunchTime()
        }
    }
    
    /// Stops all trackers to disable the functionality of the SDK.
    ///
    /// This method is responsible for deactivating all tracking mechanisms provided by the SDK,
    /// including screen tracking, ANR detection, crash reporting, memory warning observation,
    /// network activity monitoring, launch time tracking, and other related features.
    ///
    /// - Note: This method is called when `enableAllTracking` is false, ensuring that the SDK
    ///         ceases all tracking activity. However, the **Remote Configuration Updater**
    ///         remains active to monitor and update the enable/disable state.
    ///
    private static func stopAllTrackers() {
        
        logger.info("BlueTriangle :: SDK is in disabled mode.")
        
        self.endSession()
        self.stopHttpNetworkCapture()
        self.stopHttpGroupedChildCapture()
        self.stopCrashAndMetricKitTracking()
        self.stopMemoryWarning()
        self.stopANR()
        self.stopNetworkErrorWatchDog()
        self.stopScreenTracking()
        self.stopBreadcrumbs()
        self.stopAppInstallUpdateTracker()
        self.stopAppForceRestartTracker()
        self.stopNetworkStatus()
        self.stopLaunchTime()
        self.clearAllCache()
    }

    // We want to allow multiple configurations for testing
    internal static func reconfigure(
        configuration: BlueTriangleConfiguration = .init(),
        session: Session? = nil,
        logger: Logging? = nil,
        uploader: Uploading? = nil,
        timerFactory: ((Page, BTTimer.TimerType, Bool) -> BTTimer)? = nil,
        shouldCaptureRequests: Bool? = nil,
        internalTimerFactory: (() -> InternalTimer)? = nil,
        requestCollector: CapturedRequestCollecting? = nil
    ) {
        
        lock.sync {
            
            self.configuration = configuration
            initialized = true
            if let session = session {
                self._session = session
            }
            if let logger = logger {
                self.logger = logger
            }
            if let uploader = uploader {
                self.uploader = uploader
            }
            if let timerFactory = timerFactory {
                self.timerFactory = timerFactory
            }
            if let shouldCaptureRequests = shouldCaptureRequests {
                self.shouldCaptureRequests = shouldCaptureRequests
            }
            if let internalTimerFactory = internalTimerFactory {
                self.internalTimerFactory = internalTimerFactory
            }
            self.setNetworkRequestCapture(requestCollector)
        }
    }
}

// MARK: - Timer
public extension BlueTriangle {
    /// Creates a timer timer to measure the duration of a user interaction.
    ///
    /// The returned timer is not running. Call ``BTTimer/start()`` before passing to ``endTimer(_:purchaseConfirmation:)``.
    ///
    /// - note: ``configure(_:)`` must be called before attempting to create a timer.
    ///
    /// - Parameters:
    ///   - page: An object providing information about the user interaction being timed.
    ///   - timerType: The type of timer.
    /// - Returns: The new timer.
    @objc
    static func makeTimer(page: Page, timerType: BTTimer.TimerType = .main, isGroupedTimer: Bool = false) -> BTTimer {
        lock.lock()
       // precondition(initialized, "BlueTriangle must be initialized before sending timers.")
        let timer = timerFactory(page, timerType, isGroupedTimer)
        lock.unlock()
        return timer
    }

    /// Creates a running timer to measure the duration of a user interaction.
    ///
    /// - note: ``configure(_:)`` must be called before attempting to start a timer.
    ///
    /// - Parameters:
    ///   - page: An object providing information about the user interaction being timed.
    ///   - timerType: The type of timer.
    /// - Returns: The running timer.
    @objc
    static func startTimer(page: Page, timerType: BTTimer.TimerType = .main, isGroupedTimer: Bool = false) -> BTTimer {
        let timer = makeTimer(page: page, timerType: timerType, isGroupedTimer: isGroupedTimer)
        timer.start()
        return timer
    }

    /// Ends a timer and upload it to Blue Triangle for processing.
    /// - Parameters:
    ///   - timer: The timer to upload.
    ///   - purchaseConfirmation: An object describing a purchase confirmation interaction.
    @objc
    static func endTimer(_ timer: BTTimer, purchaseConfirmation: PurchaseConfirmation? = nil) {
        timer.end()
        
        self.clarityConnector.refreshClaritySessionUrlCustomVariable()
        
        if let session = session(), timer.enableAllTracking {
            purchaseConfirmation?.orderTime = timer.endTime
            let purchaseConfirmation = purchaseConfirmation?.makeCopy()
            if let purchaseConfirmation {
                sessionManager?.deduplicatePurchase(purchaseConfirmation)
            }
            if let event = timer.getEvent() {
                timer.nativeAppProperties.eventId = event.id
            }
            let request: Request
            lock.lock()
            do {
                request = try configuration.requestBuilder.builder(session, timer, purchaseConfirmation)
                lock.unlock()
            } catch {
                lock.unlock()
                logger.error(error.localizedDescription)
                return
            }
            uploader.send(request: request)

            let props = timer.nativeAppProperties
            logger.info("""
            BlueTriangle :: Responsiveness for \(timer.getPageName()) — \
            grade: \(props.responsivenessGrade ?? 0), \
            meta: \(props.responsivenessMeta ?? "{}")
            """)

            anrWatchDog?.uploadAnrReportForPage(pageName: timer.getPageName(), uuid: timer.uuid, segment: timer.getTrafficSegment(), pageType: timer.page.pageType, startTime: timer.startTime)
            memoryWarningWatchDog?.uploadMemoryWarningReport(pageName: timer.getPageName(), uuid: timer.uuid, segment: timer.getTrafficSegment(), pageType: timer.page.pageType, startTime: timer.startTime)
            networkErrorWatchDog?.uploadNetworkErrorReport(pageName: timer.getPageName(), uuid: timer.uuid, segment: timer.getTrafficSegment(), pageType: timer.page.pageType, startTime: timer.startTime)
            nsExeptionReporter?.uploadErrorForPage(pageName: timer.getPageName(), uuid: timer.uuid, segment: timer.getTrafficSegment(), pageType: timer.page.pageType, startTime: timer.startTime)
#if os(iOS)
            if #available(iOS 14.0, *) {
                metricKitWatchDog?.uploadPendingDiagnosticReports(pageName: timer.getPageName(), uuid: timer.uuid, segment: timer.getTrafficSegment(), pageType: timer.page.pageType, startTime: timer.startTime)
            }
#endif
        }
    }
}

// MARK: - Custom Metrics
public extension BlueTriangle{
    
    private static func _setCustomVariable(_ value: Any?, _ key: String) {
        
        guard enableAllTracking else{
            return
        }
        
        if let value = value {
            do {
                let anyValue = try AnyCodable(value)
                self.metrics[key] = anyValue
            } catch {
                logger.error("Unable to convert \(value) to an `Encodable` representation.")
            }
        }else{
            self.metrics.removeValue(forKey: key)
        }
    }
    
    private static func _getCustomVariable(_ key: String) -> String? {
        
        guard enableAllTracking else{
            return nil
        }
        
        if let stringValue = self.metrics[key]?.stringValue {
            return stringValue
        } else if let doubleValue = self.metrics[key]?.doubleValue {
            return String(doubleValue)
        } else if let boolValue = self.metrics[key]?.boolValue{
            return String(boolValue)
        } else if let intValue = self.metrics[key]?.intValue {
            return String(intValue)
        } else if let int64Value = self.metrics[key]?.int64Value {
            return String(int64Value)
        } else if let uint64Value = self.metrics[key]?.uint64Value{
            return String(uint64Value)
        }
        return nil
    }
    
    /// Sets a custom variable with the specified name and string value.
    ///
    /// - Parameters:
    ///   - name: The name of the custom variable to set.
    ///   - value: The string value to associate with the variable.
    ///            If the `name` already exists, `value` replaces the existing associated value. If `name`
    ///            isn’t already a key in the dictionary, the `(name, value)` pair is added.
    ///
    /// This method allows setting a custom variable where the associated value is of type `String`.
    ///
    @objc(setCustomVariable:strValue:)
    static func setCustomVariable(_ name: String, value: String) {
        _setCustomVariable(value, name)
    }
    
    /// Sets a custom variable with the specified name and value
    ///
    /// - Parameters:
    ///   - name: The name of the custom variable to set.
    ///   - value: The value to associate with the variable.
    /// If `key` already exists,
    ///     `value` replaces the existing associated value. If `key` isn’t already a key of the
    ///     dictionary, the `(key, value)` pair is added.
    ///
    ///This method allows setting a custom variable where the associated value is of type `NSNumber`.
    ///
    @objc(setCustomVariable:numValue:)
    static func setCustomVariable(_ name: String, value: NSNumber) {
        _setCustomVariable(value, name)
    }
    
    /// Sets a custom variable with the specified name and value.
    ///
    /// - Parameters:
    ///   - name: The name of the custom variable to set.
    ///   - value: The value to associate with the variable, which is of a `Numeric` type (e.g., `Int`, `Double`).
    ///            If the `name` already exists, `value` replaces the existing associated value. If `name`
    ///            isn’t already a key in the dictionary, the `(name, value)` pair is added.
    ///
    /// This method provides a flexible way to associate numeric values with a custom variable name.
    ///
    static func setCustomVariable<T: Numeric>(_ name: String, value: T) {
        _setCustomVariable(value, name)
    }
    
    /// Sets a custom variable with the specified name and value
    ///
    /// - Parameters:
    ///   - name: The name of the custom variable to set.
    ///   - value: The value to associate with the variable.
    /// If `key` already exists,
    ///     `value` replaces the existing associated value. If `key` isn’t already a key of the
    ///     dictionary, the `(key, value)` pair is added.
    ///
    ///This method allows setting a custom variable where the associated value is of type `Bool`.
    ///
    @objc(setCustomVariable:boolValue:)
    static func setCustomVariable(_ name: String, value: Bool) {
        _setCustomVariable(value, name)
    }
    
    /// Sets multiple custom variables based on the provided dictionary.
    ///
    /// - Parameter variables: A dictionary containing key-value pairs where
    ///
    @objc
    static func setCustomVariables(_ variables : [String: String] ) {
        for (name, value) in variables {
            self.setCustomVariable(name, value: value)
        }
    }
    
    /// Retrieves the value of a custom variable by its name.
    ///
    /// - Parameter name: The name of the custom variable to retrieve.
    ///
    /// - Returns: The value associated with the custom variable, or `nil`
    ///   if the variable does not exist ..
    ///
    @objc
    static func getCustomVariable(_ name: String) -> String?{
        return _getCustomVariable(name)
    }
    
    /// Retrieves custom variables in the form of a dictionary of key-value pairs.
    ///
    /// - Returns: A dictionary where the keys are the  names and the values are their corresponding string values.
    ///
    @objc
    static func getCustomVariables() -> [String: String] {
        
        guard enableAllTracking else{
            return [:]
        }
        
        var stringDict: [String: String] = [:]
        for (key, _) in self.metrics {
            if let stringValue = getCustomVariable(key){
                stringDict[key] = stringValue
            }
        }
        return stringDict
    }
    
    /// Clear custom variable for name from the dictionary.
    ///
    /// - Parameter name: The name of the custom variable to clear.
    ///
    @objc
    static func clearCustomVariable(_ name : String){
        guard enableAllTracking else{
            return
        }
        
        self.metrics.removeValue(forKey: name)
    }
    
    /// Clears all custom variables from the dictionary.
    ///
    /// This function resets the  dictionary to an empty state, removing all previously set custom variables.
    ///
    @objc
    static func clearAllCustomVariables() {
        
        guard enableAllTracking else{
            return
        }
        
        self.metrics = [:]
    }
}

// MARK: - Network Capture
public extension BlueTriangle {
    internal static func timerDidStart(_ type: BTTimer.TimerType, page: Page, startTime: TimeInterval, isGroupTimer: Bool = false) {
        guard case .main = type else {
            return
        }

        Task {
            await getNetworkRequestCapture()?.start(page: page, startTime: startTime, isGroupTimer: isGroupTimer)
        }
    }
    /// Returns a timer for network capture.
    ///
    /// Starts a timer whenever either is needed - network capture (`shouldCaptureRequests`/
    /// `networkSampleRate`) or non-fatal error reporting (`shouldReportNonFatalErrors`/
    /// `nonFatalErrorSampleRate`, via `NetworkErrorWatchDog` if the request fails). Only when BOTH
    /// are off is there nothing downstream that could use the timer, so it returns `nil` then. The
    /// capture functions below still gate the wcdv02.rcv network-capture recording on
    /// `shouldCaptureRequests` themselves, since a timer existing doesn't mean capture is wanted.
    static func startRequestTimer() -> InternalTimer? {
        guard shouldCaptureRequests || shouldReportNonFatalErrors else {
            return nil
        }
        var timer = internalTimerFactory()
        timer.start()
        return timer
    }
    
    static func setGroupName(_ groupName: String) {
        if configuration.enableGrouping {
            BlueTriangle.groupTimer.setGroupName(groupName)
        }
    }
    
    static func setNewGroup(_ newGroup: String) {
        if configuration.enableGrouping {
            BlueTriangle.groupTimer.setNewGroup(newGroup)
        }
    }
    
    internal static func updateCaptureRequest(pageName : String, startTime: Millisecond){
        Task {
            await getNetworkRequestCapture()?.update(pageName: pageName, startTime: startTime)
        }
    }
    
    static func captureRequest(timer: InternalTimer, response: URLResponse?, method: String? = nil) {
        Task {
            if shouldCaptureRequests {
                await getNetworkRequestCapture()?.collect(timer: timer, response: response, method: method)
                await recardNetworkFor(CapturedRequest(timer: timer, relativeTo: 0, response: response, method: method))
            }
        }
    }

    internal static func captureRequest(timer: InternalTimer, response: CustomResponse) {
        Task {
            if shouldCaptureRequests {
                await getNetworkRequestCapture()?.collect(timer: timer, response: response)
                await recardNetworkFor(CapturedRequest(timer: timer, relativeTo: 0, response: response))
            }
        }
        reportNetworkErrorIfNeeded(method: response.method, url: response.url, error: response.error)
    }

    /// Captures a network request.
    /// - Parameters:
    ///   - timer: The request timer.
    ///   - tuple: The asynchronously-delivered tuple containing the request contents as a Data instance and a URLResponse.
    static func captureRequest(timer: InternalTimer, tuple: (Data, URLResponse), method: String? = nil) {
        Task {
            if shouldCaptureRequests {
                await getNetworkRequestCapture()?.collect(timer: timer, response: tuple.1, method: method)
                await recardNetworkFor(CapturedRequest(timer: timer, relativeTo: 0, response: tuple.1, method: method))
            }
        }
    }

    static func captureRequest(timer: InternalTimer, request : URLRequest, error: Error?) {
        Task {
            if shouldCaptureRequests {
                await getNetworkRequestCapture()?.collect(timer: timer, request: request, error: error)
                await recardNetworkFor(CapturedRequest(timer: timer, relativeTo: 0, request: request, error: error))
            }
        }
        reportNetworkErrorIfNeeded(method: request.httpMethod, url: request.url?.absoluteString, error: error)
    }
    /// Captures a network request.
    /// - Parameter metrics: An object encapsulating the metrics for a session task.
    static func captureRequest(metrics: URLSessionTaskMetrics, error : Error?) {
        Task {
            if shouldCaptureRequests {
                await getNetworkRequestCapture()?.collect(metrics: metrics, error: error)
                await recardNetworkFor(CapturedRequest(metrics: metrics, relativeTo: 0, error: error))
            }
        }
        reportNetworkErrorIfNeeded(method: metrics.transactionMetrics.last?.request.httpMethod, url: metrics.transactionMetrics.last?.request.url?.absoluteString, error: error)
    }

    /// Feeds a failed request's method/URL/error to `NetworkErrorWatchDog`, same as the other
    /// failure-carrying `captureRequest` overloads above - a no-op when there's no error or no URL
    /// to report.
    private static func reportNetworkErrorIfNeeded(method: String?, url: String?, error: Error?) {
        guard let error, let url, !url.isEmpty else { return }
        networkErrorWatchDog?.raiseNetworkError(method: method, url: url, error: error)
    }

    private static func recardNetworkFor(_ request: CapturedRequest) async {
        guard let _ = getNetworkRequestCapture() else { return }
        await BlueTriangle.reportAutoCheckoutFor(request)
        BlueTriangle.reportNetworkBreadcrumbFor(request)
    }
    
    private static func reportAutoCheckoutFor(_ request: CapturedRequest) async {
        await BlueTriangle.checkoutEvent.onCheckoutEvent(NetworkCheckoutEvent(url: request.url, statusCode: request.statusCode))
    }
    
    internal static func startGroupTimerRequest(page : Page, startTime : Millisecond) async {
        await getGroupRequestCapture()?.start(page: page, startTime: startTime)
    }
    
    internal static func captureGroupRequest(startTime : Millisecond, endTime: Millisecond, groupStartTime: Millisecond, response: CustomPageResponse) async {
        await getGroupRequestCapture()?.collect(startTime: startTime, endTime: endTime, groupStartTime: groupStartTime, response: response)
    }
    
    internal static func uploadGroupedViewCollectedRequests() async {
        await getGroupRequestCapture()?.uploadCollectedRequests()
    }
    
    internal static func collectBreadcrumb(_ breadcrumb : BreadcrumbEvent) {
        self.breadcrumbManager?.collectBreadcrumb(breadcrumb)
    }
    
    private static func reportNetworkBreadcrumbFor(_ request: CapturedRequest) {
        BlueTriangle.collectBreadcrumb(NetworkRequestEvent(url: request.url, method: request.nativeAppProperty.httpMethod ?? "", statusCode: request.statusCode ?? ""))
    }
}

// MARK: - Error Tracking
public extension BlueTriangle {

    /// Uploads a crash timer and a corresponding report to Blue Triangle for processing.
    /// - Parameter error: The error to upload.
    static func logError<E: Error>(
        _ error: E,
        file: StaticString = #fileID,
        function: StaticString = #function,
        line: UInt = #line
    ) {
        nsExeptionReporter?.uploadError(error, stackTrace: nil, file: file, function: function, line: line)
    }

    /// Reports an error the host app has already caught, for external reporting from its own error/crash
    /// handling.
    ///
    /// - Parameters:
    ///   - isFatal: `false` (the default `logError` behavior) uploads immediately. `true` saves
    ///     the current session/page/breadcrumb context and reports it on the app's *next* launch instead -
    ///     matching how a real crash is handled, since the process may not survive long enough for a
    ///     network request started now to complete.
    ///   - stackTrace: A caller-supplied stack trace string (e.g. from the host app's own crash
    ///     reporter), sent as-is in `NATIVEAPP.stackTrace`. `nil` by default.
    static func logError<E: Error>(
        _ error: E,
        isFatal: Bool = false,
        stackTrace: String? = nil,
        file: StaticString = #fileID,
        function: StaticString = #function,
        line: UInt = #line
    ) {
        if isFatal {
            nsExeptionReporter?.logFatalError(error, stackTrace: stackTrace, file: file, function: function, line: line)
        } else {
            nsExeptionReporter?.uploadError(error, stackTrace: stackTrace, file: file, function: function, line: line)
        }
    }
}

// MARK: - Crash Reporting
extension BlueTriangle {
    // Only constructs the reporter - this also migrates any crash persisted from a previous launch
    // into a PendingCrashRecord (see `CrashReportManager.init`), which must happen regardless of
    // sampling. The live NSException handler is installed separately in `startCrashReporters()`,
    // gated by `shouldReportFatalErrors`.
    static func configureCrashTracking(with crashConfiguration: CrashReportConfiguration) {
        nsExeptionReporter = CrashReportManager(crashReportPersistence: CrashReportPersistence.self,
                                                logger: logger,
                                                uploader: uploader,
                                                session: {session()})
    }


    public static func startCrashTracking() {
#if DEBUG
        SignalHandler.enableCrashTracking(withApp_version: Device.sdkVersion, debug_log: true, bttSessionID: "\(sessionID)")
#else
        SignalHandler.enableCrashTracking(withApp_version: Device.sdkVersion, debug_log: false, bttSessionID: "\(sessionID)")
#endif
    }

    // Only constructs the reporter - this also migrates any signal crash persisted from a previous
    // launch into a PendingCrashRecord (see `BTSignalCrashReporter.configureSignalCrashHandling`),
    // which must happen regardless of sampling. `SignalHandler.reportsFolderPath()` lazily
    // self-initializes the C-level report-folder path if needed, so this is safe to call without
    // `SignalHandler.enableCrashTracking` ever having run. The live signal handler is installed
    // separately in `startCrashReporters()`, gated by `shouldReportFatalErrors` - it's only ever
    // called when actually needed, since `SignalHandler`'s registration is a one-time latch (it
    // won't re-register on a later call if disabled again right after).
    static func configureSignalCrash(with crashConfiguration: CrashReportConfiguration, debugLog : Bool) {
        signalCrashReporter = BTSignalCrashReporter(directory: SignalHandler.reportsFolderPath(), logger: logger)
        signalCrashReporter?.configureSignalCrashHandling(configuration: crashConfiguration)
    }


    public static func storeException(exception: NSException) {
        if let session = session() {
            let lastPage = BTTScreenLifecycleTracker.lastPage
            let pageName = BlueTriangle.recentTimer()?.getPageName() ?? lastPage?.name
            let segment = BlueTriangle.recentTimer()?.getTrafficSegment() ?? lastPage?.segment ?? session.trafficSegmentName
            let pageType = BlueTriangle.recentTimer()?.page.pageType ?? lastPage?.pageType ?? session.pageType
            var nativeApp = NativeAppProperties.nstEmpty
            nativeApp.breadcrumbs = BlueTriangle.breadcrumbManager?.breadcrumbs()
            nativeApp.eMeta = EMetaBuilder.build(source: .nsException, build: EMetaBuilder.currentBuild, arch: EMetaBuilder.currentArch)
            let crashReport = CrashReport(sessionID: sessionID, exception: exception, pageName: pageName, segment: segment, pageType: pageType, nativeApp: nativeApp)
            PendingCrashRecordStore.save(crashReport, key: .pendingFatalErrorRecord)
        }
    }
}

//MARK: - ANR Tracking
extension BlueTriangle{
    static func configureANRTracking(with enabled: Bool, enableStackTrace : Bool, interval: TimeInterval){
        if enabled{
            self.anrWatchDog = ANRWatchDog(
                mainThreadObserver: MainThreadObserver.live,
                session: {session()},
                uploader: configuration.uploaderConfiguration.makeUploader(logger: logger, failureHandler: RequestFailureHandler(
                    file: .requests,
                    logger: logger)),
                logger: BlueTriangle.logger)
            
            self.anrWatchDog?.errorTriggerInterval = interval
            self.anrWatchDog?.enableStackTrace = enableStackTrace
            if enabled {
                MainThreadObserver.live.setUpLogger(logger)
                MainThreadObserver.live.start()
                self.anrWatchDog?.start()
            }
        }
    }
}

// MARK: - Screen Tracking
extension BlueTriangle{
    static func configureScreenTracking(with enabled: Bool){
        screenTracker = BTTScreenLifecycleTracker()
        screenTracker?.setLifecycleTracker(enabled)
        screenTracker?.setUpLogger(logger)
        
#if os(iOS)
        BTTWebViewTracker.shouldCaptureRequests = shouldCaptureRequests
        UIViewController.setUpVcSwizzling()
#endif
    }
}

// MARK: - Breadcrumbs
extension BlueTriangle{
    static func configureBreadcumbs(){
        breadcrumbManager = BreadcrumbManager(collector: BreadcrumbCollector(logger: logger))
    }
    
    static func configureAppInstallUpdateTracker(){
        let appInstallReporter = AppInstallReporter(using: {self.session()},
                                                    uploader: uploader,
                                                    logger: logger)
                                                    
        appInstallUpdateTracker = AppInstallUpdateTracker(appInstallReporter, logger)
    }
    
    static func configureAppForceRestartTracker(){

        let forceKillReporter = AppForceRestartReporter(using: {self.session()},
                                                    uploader: uploader,
                                                    logger: logger)
                                                    
        appForceRestartTracker = AppForceRestartTracker(forceKillReporter, logger)
    }
}

// MARK: - Network State
extension BlueTriangle{
    static func configureMonitoringNetworkState(with enabled: Bool){
        if enabled {
            networkStateMonitor = NetworkStateMonitor.init(logger)
        }
    }
}


// MARK: - LaunchTime
extension BlueTriangle{
    
    static func configureLaunchTime(with enabled: Bool){
        if enabled{
            let launchMonitor = LaunchTimeMonitor(logger: logger)
            launchTimeReporter = LaunchTimeReporter(using: {session()},
                                                    uploader: configuration.uploaderConfiguration.makeUploader(logger: logger, failureHandler: RequestFailureHandler(
                                                        file: .requests,
                                                        logger: logger)),
                                                    logger: BlueTriangle.logger,
                                                    monitor: launchMonitor)
            
        }
    }
}

//MARK: - Memory Warning
extension BlueTriangle{
    static func configureMemoryWarning(with enabled: Bool){
        if enabled{
#if os(iOS)
            memoryWarningWatchDog = MemoryWarningWatchDog(
                session: {session()},
                uploader: configuration.uploaderConfiguration.makeUploader(logger: logger, failureHandler: RequestFailureHandler(
                    file: .requests,
                    logger: logger)),
                logger: BlueTriangle.logger)
            self.memoryWarningWatchDog?.start()
#endif
        }
    }
}

//MARK: - Network Error
extension BlueTriangle{
    static func configureNetworkErrorWatchDog(){
        networkErrorWatchDog = NetworkErrorWatchDog(
            session: {session()},
            uploader: configuration.uploaderConfiguration.makeUploader(logger: logger, failureHandler: RequestFailureHandler(
                file: .requests,
                logger: logger)),
            logger: BlueTriangle.logger)
    }
}

//MARK: - MetricKit
extension BlueTriangle{
    static func configureMetricKit(with crashConfiguration: CrashReportConfiguration){
        switch crashConfiguration {
        case .nsException:
#if os(iOS)
            metricKitWatchDog = MetricKitWatchDog(
                session: {session()},
                uploader: configuration.uploaderConfiguration.makeUploader(logger: logger, failureHandler: RequestFailureHandler(
                    file: .requests,
                    logger: logger)),
                logger: BlueTriangle.logger)
            self.metricKitWatchDog?.start()
#endif
        }
    }
}

//MARK: - Session Expiry
extension BlueTriangle{
    
    /// The session manager is responsible for handling session-related functionality,
    /// such as timing and lifecycle management.
    ///
    /// - Parameters:
    ///   - expiry: The session expiry duration in milliseconds.
    ///
    /// - Behavior:
    ///   - If `enableAllTracking` is true, the SDK uses `SessionManager` to handle
    ///     session management for the active tracking mode.
    ///   - If `enableAllTracking` is false, the SDK uses `DisableModeSessionManager` to manage
    ///     session activity while tracking is disabled.
    ///   - If the correct session manager is already set, no action is taken to avoid redundant reconfiguration.
    ///
    ///
    static func configureSessionManager(forModeWithExpiry expiry: Millisecond){
        if self.enableAllTracking{
            if let _ = sessionManager as? SessionManager {
                return
            }
            sessionManager?.stop()
            sessionManager = enabledModeSessionManager
            sessionManager?.start(with: expiry)
        }else{
            if let _ = sessionManager as? DisableModeSessionManager {
                return
            }
            sessionManager?.stop()
            sessionManager = disableModeSessionManager
            sessionManager?.start(with: expiry)
            notifyTrackingDisabled()
        }
    }
}

// MARK: - Test Support
extension BlueTriangle {
    @objc
    static func reset() {
        lock.sync {
            configuration = BlueTriangleConfiguration()
            initialized = false
        }
    }
}

// MARK: - Remote config
extension BlueTriangle {

    private static var _onConfigurationChanged: ((SdkConfiguration) -> Void)?
    private static var _lastConfiguration: SdkConfiguration?
    private static var _lastConfigSession: SessionData?

    /// Called on the main queue with the configuration applied to the SDK for the current session
    /// (new session and every app launch). Exposes the config to the React Native SDK, like the
    /// Android SDK's `IConfigListener.onConfigurationChanged`. If a configuration was already
    /// applied, setting this calls it at once with the latest one.
    @objc public static var onConfigurationChanged: ((SdkConfiguration) -> Void)? {
        get { trackingLock.sync { _onConfigurationChanged } }
        set {
            let lastConfig: SdkConfiguration? = trackingLock.sync {
                _onConfigurationChanged = newValue
                return _lastConfiguration
            }
            if let newValue, let lastConfig {
                DispatchQueue.main.async { newValue(lastConfig) }
            }
        }
    }

    internal static func notifyConfigurationChanged(session: SessionData) {
        let config = SdkConfiguration(session: session, enableAllTracking: enableAllTracking)
        let callback: ((SdkConfiguration) -> Void)? = trackingLock.sync {
            _lastConfigSession = session
            _lastConfiguration = config
            return _onConfigurationChanged
        }
        guard let callback else { return }
        DispatchQueue.main.async { callback(config) }
    }

    /// Sends the last applied configuration again with the new `enableAllTracking` value,
    /// so React Native is told when remote config turns tracking off or on.
    internal static func notifyEnableAllTrackingChanged() {
        guard let session = trackingLock.sync({ _lastConfigSession }) else { return }
        notifyConfigurationChanged(session: session)
    }

    /// Tells React Native that tracking is off. Called when the SDK switches to disabled mode,
    /// including at launch, when no session (and so no session config) exists.
    internal static func notifyTrackingDisabled() {
        // A fresh session holds the SDK's current settings, with every sampling decision off.
        let config = SdkConfiguration(session: SessionData(expiration: 0), enableAllTracking: false)
        let callback: ((SdkConfiguration) -> Void)? = trackingLock.sync {
            _lastConfigSession = nil
            _lastConfiguration = config
            return _onConfigurationChanged
        }
        guard let callback else { return }
        DispatchQueue.main.async { callback(config) }
    }

    /// Clears the callback and the last configuration it would replay. For tests only.
    internal static func resetConfigurationCallback() {
        trackingLock.sync {
            _onConfigurationChanged = nil
            _lastConfiguration = nil
            _lastConfigSession = nil
        }
    }

    internal static func updateNetworkSampleRate(_ rate : Double) {
        configuration.networkSampleRate = rate
    }

    internal static func updateFatalErrorSampleRate(_ rate: Double) {
        configuration.fatalErrorSampleRate = rate
    }

    internal static func updateNonFatalErrorSampleRate(_ rate: Double) {
        configuration.nonFatalErrorSampleRate = rate
    }

    internal static func updateFatalErrorReportingFlags() {
        if let sessionData = sessionData() {
            shouldReportFatalErrors = sessionData.shouldReportFatalErrors
        }

        updateCrashReportersForSampling()
#if os(iOS)
        updateMetricKitTrackingForSampling()
#endif
    }


    internal static func updateNonFatalErrorReportingFlags() {
        if let sessionData = sessionData() {
            shouldReportNonFatalErrors = sessionData.shouldReportNonFatalErrors
        }

        if configuration.ANRMonitoring && shouldReportNonFatalErrors {
            startANR()
        } else {
            stopANR()
        }

        if configuration.enableMemoryWarning && shouldReportNonFatalErrors {
            startMemoryWarning()
        } else {
            stopMemoryWarning()
        }

        if configuration.enableForceRestart && shouldReportNonFatalErrors {
            startAppForceRestartTracker()
        } else {
            stopAppForceRestartTracker()
        }

        if shouldReportNonFatalErrors {
            startNetworkErrorWatchDog()
        } else {
            stopNetworkErrorWatchDog()
        }

#if os(iOS)
        updateMetricKitTrackingForSampling()
#endif
    }
    
    internal static func updateIgnoreVcs(_ vcs : Set<String>?) {
        if let vcs = vcs{
            configuration.ignoreViewControllers = vcs
        }
    }
    
    internal static func updateGrouping(_ isEnable : Bool, idleTime : Double) {
        configuration.enableGrouping = isEnable
        configuration.groupingIdleTime = idleTime
    }
    
    internal static func updateScreenTracking(_ enabled : Bool) {
        configuration.enableScreenTracking = enabled
        screenTracker?.setLifecycleTracker(enabled)
        if enabled {
            startScreenTracking()
        } else {
            stopScreenTracking()
        }
    }
    
    internal static func updateCaptureRequests() {
        if let sessionData = sessionData(){
            shouldCaptureRequests = sessionData.shouldNetworkCapture
            _session?.wcd = shouldCaptureRequests ? 1 : 0
            if shouldCaptureRequests {
                if getNetworkRequestCapture() == nil {
                    setNetworkRequestCapture(makeCapturedRequestCollector())
                }
            } else {
                setNetworkRequestCapture(makeCapturedRequestCollector())
            }
            
            if shouldCaptureRequests {
                if getGroupRequestCapture() == nil {
                    setGroupRequestCapture(makeCapturedGroupRequestCollector())
                }
            } else {
                setGroupRequestCapture(makeCapturedGroupRequestCollector())
            }
            
#if os(iOS)
            BTTWebViewTracker.shouldCaptureRequests = shouldCaptureRequests
#endif
        }
    }
    
    internal static func updateLaunchTime(_ enabled : Bool) {
        configuration.enableLaunchTime = enabled
        if enabled {
            self.startLaunchTime()
        } else {
            self.stopLaunchTime()
        }
    }
    
    internal static func updateTrackingNetworkState(_ enabled : Bool) {
        configuration.enableTrackingNetworkState = enabled
        if enabled {
            self.startNetworkStatus()
        } else {
            self.stopNetworkStatus()
        }
    }
    
    internal static func updateCrashTracking(_ enabled : Bool) {
        configuration.crashTracking = enabled ? .nsException : .none
        if enabled {
            self.updateCrashReportersForSampling()
#if os(iOS)
            self.updateMetricKitTrackingForSampling()
#endif
        } else {
            self.stopCrashAndMetricKitTracking()
        }
    }

    internal static func updateAnrMonitoring(_ enabled : Bool) {
        configuration.ANRMonitoring = enabled
        if enabled && shouldReportNonFatalErrors {
            self.startANR()
        } else {
            self.stopANR()
        }
    }

    internal static func updateMemoryWarning(_ enabled : Bool) {
        configuration.enableMemoryWarning = enabled
        if enabled && shouldReportNonFatalErrors {
            self.startMemoryWarning()
        } else {
            self.stopMemoryWarning()
        }
    }

    internal static func updateResponsiveness(_ enabled : Bool) {
        configuration.enableScreenResponsiveness = enabled
    }

    internal static func updateWebViewStitching(_ enabled : Bool) {
        configuration.enableWebViewStitching = enabled
#if os(iOS)
        BTTWebViewTracker.enableWebViewStitching = enabled
#endif
    }
    
    internal static func updateGroupingTapDetection(_ enabled : Bool) {
        configuration.enableGroupingTapDetection = enabled
        breadcrumbManager?.updateBreadcrumbFeatures()
#if os(iOS)
        if enabled {
            UIApplication.setUpActionSwizzling()
        }
#endif
    }
    
    internal static func updateCheckoutTracking(_ enabled: Bool) {
        configuration.checkoutTrackingEnabled = enabled
    }

    internal static func updateCheckoutClassNames(_ classNames: [String]) {
        configuration.checkoutClassName = classNames
    }

    internal static func updateCheckoutURL(_ url: String) {
        configuration.checkoutURL = url
    }

    internal static func updateCheckoutAmount(_ amount: Double) {
        configuration.checkoutAmount = amount
    }

    internal static func updateCheckoutCartCount(_ count: Int) {
        configuration.checkoutCartCount = count
    }

    internal static func updateCheckoutCartCountCheckout(_ count: Int) {
        configuration.checkoutCartCountCheckout = count
    }

    internal static func updateCheckoutOrderNumber(_ orderNumber: String) {
        configuration.checkoutOrderNumber = orderNumber
    }

    internal static func updateCheckoutTimeValue(_ timeValue: Int) {
        configuration.checkoutTimeValue = timeValue
    }
    
    internal static func updateAppInstall(_ enable: Bool) {
        configuration.enableAppInstall = enable
        if enable {
            startAppInstallUpdateTracker()
        } else {
            stopAppInstallUpdateTracker()
        }
    }
    
    internal static func updateForceRestart(_ enable: Bool) {
        configuration.enableForceRestart = enable
        if enable && shouldReportNonFatalErrors {
            startAppForceRestartTracker()
        } else {
            stopAppForceRestartTracker()
        }
    }
    
    internal static func updateForceRestartDuration(_ duration: Double) {
        configuration.forceRestartDuration = duration
    }
    
    internal static func updateIgnoreBreadcrumbs(_ breadcrumbs : Set<String>?) {
        if let breadcrumbs = breadcrumbs{
            configuration.ignoreBreadcrumbs = breadcrumbs
        }
        breadcrumbManager?.updateBreadcrumbFeatures()
    }
    
    internal static func updateEnableBreadcrumbs(_ enabled: Bool) {
        configuration.enableBreadcrumbs = enabled
        breadcrumbManager?.updateBreadcrumbFeatures()
        if enabled {
            startBreadcrumbs()
        } else {
            stopBreadcrumbs()
        }
    }
    
    internal static func saveBreadcrumbsToDisk() {
        breadcrumbManager?.saveBreadcrumbsToDisk()
    }

    internal static func updateConfigKey(_ configKey: String) {
        configuration.configKey = configKey
    }
}

extension BlueTriangle {
    internal static func reportAppInstall() {
        appInstallUpdateTracker?.reportAppInstall()
    }
}
