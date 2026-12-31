//
//  MetricKitDiagnosticKind.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

#if os(iOS)
enum MetricKitDiagnosticKind {
    case crash
    case excessCPUUsage
    case heavyDiskWrite
    case hang
    case slowLaunch

    var errorType: BTErrorType {
        switch self {
        case .crash: return .nativeAppCrash
        case .excessCPUUsage: return .excessCPUUsage
        case .heavyDiskWrite: return .heavyDiskWrite
        case .hang: return .anrWarning
        case .slowLaunch: return .slowLaunch
        }
    }

    var event: BTTEvent {
        switch self {
        case .crash: return BTTEvents.nativeAppCrash
        case .excessCPUUsage: return BTTEvents.excessCPUUsage
        case .heavyDiskWrite: return BTTEvents.heavyDiskWrite
        case .hang: return BTTEvents.anrWarning
        case .slowLaunch: return BTTEvents.slowLaunch
        }
    }
}
#endif
