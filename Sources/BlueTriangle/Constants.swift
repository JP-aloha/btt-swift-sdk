//
//  Constants.swift
//
//  Created by Mathew Gacy on 10/8/21.
//  Copyright © 2021 Blue Triangle. All rights reserved.
//

import Foundation

enum Constants {
    enum Breadcrums {
        enum UILifeCycle {
            static let onAppear = "onAppear"
            static let onDisappear = "onDisappear"
            static let viewDidLoad = "viewDidLoad"
            static let viewWillAppear = "viewWillAppear"
            static let viewDidAppear = "viewDidAppear"
            static let viewDidDisappear = "viewDidDisappear"
        }
        
        enum AppLifeCycle {
            static let didFinishLaunch = "didFinishLaunch"
            static let didBecomeActive = "didBecomeActive"
            static let willTerminate = "willTerminate"
            static let didEnterBackground = "didEnterBackground"
            static let willEnterForeground = "willEnterForeground"
        }
        
        enum Orientation {
            static let className = "orientation"
            static let portrait = "portrait"
            static let landscape = "landscape"
        }
        
        enum Keyboard {
            static let className = "keyboard"
            static let shown = "shown"
            static let hidden = "hidden"
        }
        
        enum Default {
            static let capacity = 150
            /// Bytes of breadcrumbs the native crash handler keeps (`MAX_BREADCRUMB_LENGTH` in SignalHandler.m).
            static let crashHandlerLimit = 16384
            /// Most UTF-8 bytes a breadcrumb value keeps; anything after is cut off.
            static let maxValueLength = 100
            /// Most UTF-8 bytes a breadcrumb URL keeps; anything after is cut off.
            static let maxURLLength = 200
            /// Largest saved breadcrumb file read at launch. With cut values a file stays below this (150 breadcrumbs of
            /// about 1 KB at most, usually well under 50 KB); a bigger one is from an older version and is deleted unread.
            static let maxDiskFileSize = 204_800 // 200 KB
        }
    }
        
    enum EntryType {
        static let resource = "resource"
        static let screen = "screen"
    }
    
    static let browser = "Native App"
    static let device = "Mobile"
    static let os = "iOS"
    static let defaultConfigKey = "unknown"
    static let tapAction = "tap"
    static let globalUserIDKey = "com.bluetriangle.kGlobalUserIDUserDefault"
    static let globalPropertiesStoreKey = "com.bluetriangle.analytics.GlobalPropertiesStore"
    static let persistenceDirectory = "com.bluetriangle.sdk"
    static let sdkProductIdentifier = "btt-swift-sdk"
    static let cacheRequestsDirectory = "CacheRequests"
   
    
    // Settings
    static let minimumSampleInterval: TimeInterval = 1 / 60
    static let sessionTimeoutInMinutes = 30
    static let userSessionTimeoutInDays = 365
    static let maxPayloadAttempts = 3

    enum Responsiveness {
        static let relativeTolerance: Double = 1.5
        static let absoluteFloorMs: Millisecond = 3
        static let hangFloorMs: Millisecond = 750
    }

    // Endpoints
    static let capturedRequestEndpoint: URL = "https://d.btttag.com/wcdv02.rcv"
    static let errorEndpoint: URL = "https://d.btttag.com/err.rcv"
    static let timerEndpoint: URL = "https://d.btttag.com/analytics.rcv"
    static func configEndPoint(for siteId: String) -> URL? {
        guard let url = URL(string: "https://\(siteId).btttag.com/config.php?siteID=\(siteId)&os=\(Constants.os)&osver=\(Device.osVersion)&app=\(Device.appVersion)&sdk=\(Device.sdkVersion)") else {
            return nil
        }
        return url
    }

    // Crash Tracking
    static let autoCheckoutPageName = "PurchaseConfirmation"
    static let defaultTraficSegment = "Main Segment"
    static let defaultPageType = "Main Group"
    static let bttConfigUpdate = "BTTConfigUpdate"
    static let crashReportFilename = "com.bluetriangle.crash"
    static let crashReportLineSeparator = "~~"
    static let excludedValue = "20"
    static let startupDelay: TimeInterval = 10
    static let minPgTm : Millisecond = 15
    
    static let crashSignpostName: StaticString = "MatricKitCrash"
    static let externalFatalErrorSignpostName: StaticString = "ExteralFatalError"
    
    static let pendingCrashRecordExpiry: TimeInterval = 60 * 60 * 24 * 3
    static let metricsCharacterLimit = 1024
    static let metricsSizeLimit = 3_000_000

    // Logging
    static let loggingSubsystem = "com.bluetriangle.sdk"
    static let loggingCategory = "tracker"
    
    static let LAUNCH_TIME_PAGE_GROUP = "LaunchTime"
    static let LAUNCH_TIME_TRAFFIC_SEGMENT = "LaunchTime"
    static let SCREEN_TRACKING_PAGE_TYPE = "ScreenTracker"
    static let SCREEN_TRACKING_TRAFFIC_SEGMENT = "ScreenTracker"
    
    static let APP_INSTALL_PAGE_GROUP = "AppInstall"
    static let APP_INSTALLTRAFFIC_SEGMENT = "AppInstall"
    
    //Dynamic Config
    static let FULL_SAMPLE_RATE_ARGUMENT  = "-FullSampleRate"
    static let NEW_SESSION_ON_LAUNCH_ARGUMENT  = "-NewSessionOnLaunch"
}
