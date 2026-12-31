//
//  CrashReport.swift
//
//  Created by Mathew Gacy on 10/31/21.
//  Copyright © 2021 Blue Triangle. All rights reserved.
//

import Foundation

struct CrashReport: Codable {
    let sessionID: Identifier
    let pageName: String?
    let report: ErrorReport
    let segment: String?
    let pageType: String?
}

//Cunstructor to cunstruct Crash Report
extension CrashReport {
    
    // For NS Exception
    init(
        sessionID: Identifier,
        exception: NSException,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval =  Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName =  pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: 1,
                                  nativeApp: nativeApp,
                                  eTp: BTErrorType.nativeAppCrash.rawValue, message: exception.bttCrashReportMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
    
    // For message
    init(
        sessionID: Identifier,
        message: String,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName =  pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: 1, nativeApp: nativeApp,
                                  eTp: BTErrorType.nativeAppCrash.rawValue, message: message.bttReportMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
    
    // For message
    init(
        errorType : BTErrorType,
        sessionID: Identifier,
        message: String,
        pageName:String?,
        segment:String?,
        pageType:String?,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName =  pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: 1,
                                  eTp: errorType.rawValue, message: message.bttReportMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
}

//ANR Warning
extension CrashReport {
    init(
        sessionID: Identifier,
        ANRmessage: String,
        eCount: Int = 1,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName = pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: eCount,
                                  nativeApp: nativeApp,
                                  eTp: BTErrorType.anrWarning.rawValue, message: ANRmessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
}

//MemoryWarning
extension CrashReport {
    init(
        sessionID: Identifier,
        memoryWarningMessage: String,
        eCount: Int = 1,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName = pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: eCount,
                                  nativeApp: nativeApp,
                                  eTp: BTErrorType.memoryWarning.rawValue,
                                  message: memoryWarningMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
}

//ForceRestart
extension CrashReport {
    /// Takes `time` as a raw `Millisecond` rather than a `TimeInterval` + `.milliseconds` conversion -
    /// this value comes from `BTTActivityStore`'s persisted page start time, already stored as
    /// milliseconds; round-tripping it through `TimeInterval` (seconds, as a `Double`) and back would
    /// risk a 1ms drift from floating-point rounding, and it would then no longer match the parent
    /// page's own `nStart`.
    init(
        sessionID: Identifier,
        forceRestartMessage: String,
        eCount: Int = 1,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        time: Millisecond
    ) {
        self.sessionID = sessionID
        self.pageName = pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: eCount,
                                  nativeApp: nativeApp,
                                  eTp: BTErrorType.forceRestart.rawValue,
                                  message: forceRestartMessage,
                                  line: 1,
                                  column: 1,
                                  time: time)
    }
}

//NetworkError
extension CrashReport {
    init(
        sessionID: Identifier,
        networkErrorMessage: String,
        eCount: Int = 1,
        pageName:String?,
        segment:String?,
        pageType:String?,
        nativeApp : NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName = pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: eCount,
                                  nativeApp: nativeApp,
                                  eTp: BTErrorType.networkError.rawValue,
                                  message: networkErrorMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
}

// Raw values are the error types the server receives - do not change them.
enum BTErrorType: String {
    case nativeAppCrash = "NativeAppCrash"
    case anrWarning = "ANRWarning"
    case memoryWarning = "MemoryWarning"
    case forceRestart = "ForceRestart"
    case excessCPUUsage = "ExcessCPUUsage"
    case heavyDiskWrite = "HeavyDiskWrite"
    case slowLaunch = "SlowLaunch"
    case networkError = "NetworkError"
}

//MetricKit diagnostics
extension CrashReport {
    init(
        errorType: BTErrorType,
        sessionID: Identifier,
        message: String,
        eCount: Int = 1,
        pageName: String?,
        segment: String?,
        pageType: String?,
        nativeApp: NativeAppProperties = .nstEmpty,
        intervalProvider: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sessionID = sessionID
        self.pageName = pageName
        self.segment = segment
        self.pageType = pageType
        self.report = ErrorReport(eCnt: eCount,
                                  nativeApp: nativeApp,
                                  eTp: errorType.rawValue, message: message.bttReportMessage,
                                  line: 1,
                                  column: 1,
                                  time: intervalProvider.milliseconds)
    }
}
