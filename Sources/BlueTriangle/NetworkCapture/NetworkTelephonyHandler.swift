//
//  NetworkTelephonyHandler.swift
//  
//
//  Created by Ashok Singh on 26/09/24.
//

#if canImport(CoreTelephony)
import CoreTelephony
#endif
import Foundation

enum NetworkType: CustomStringConvertible {
    case cellular5G
    case cellular4G
    case cellular3G
    case cellular2G
    case unknown
    
    var description: String {
        switch self {
        case .cellular5G:
            return "cellular 5g"
        case .cellular4G:
            return "cellular 4g"
        case .cellular3G:
            return "cellular 3g"
        case .cellular2G:
            return "cellular 2g"
        case .unknown:
            return "cellular"
        }
    }
}
protocol NetworkTelephonyProtocol{
    func observeNetworkType(_ completion :@escaping (String?)->())
    func getNetworkTechnology() -> String?
    func getNetworkType() -> NetworkType
    func removeObserver()
}

class NetworkTelephonyHandler : NetworkTelephonyProtocol {
    
#if os(iOS)
    private let telephony: CTTelephonyNetworkInfo
#endif
    
    // iOS-specific initializer
#if os(iOS)
    init(_ telephony : CTTelephonyNetworkInfo = CTTelephonyNetworkInfo()) {
        self.telephony = telephony
    }
#else
    init() {}
#endif
    

    
    func observeNetworkType(_ completion :@escaping (String?)->()){
#if os(iOS)
        NotificationCenter
            .default
            .addObserver(forName: NSNotification.Name.CTServiceRadioAccessTechnologyDidChange,
                         object: nil,
                         queue: .main) { _ in
            if let technology = self.getNetworkTechnology() {
               completion(technology)
            }
        }
#else
        completion(nil)
#endif
    }
    
    func removeObserver(){
#if os(iOS)
        NotificationCenter
            .default
            .removeObserver(self, name: NSNotification.Name.CTServiceRadioAccessTechnologyDidChange,
                            object: nil)
#endif
    }
    
    func getNetworkTechnology() -> String? {
        
#if os(iOS)
        guard let technology = telephony.serviceCurrentRadioAccessTechnology?.values.first else {
            return nil
        }
        return technology
#else
        return nil
#endif
    }
    
    func getNetworkType() -> NetworkType {
        guard let technology = getNetworkTechnology() else {
            return .unknown
        }
        
#if os(iOS)
        if #available(iOS 14.1, *) {
            
            switch technology {
                
            case CTRadioAccessTechnologyNRNSA, CTRadioAccessTechnologyNR:
                return .cellular5G
            case CTRadioAccessTechnologyLTE:
                return .cellular4G
            case CTRadioAccessTechnologyWCDMA,
                CTRadioAccessTechnologyHSDPA,
            CTRadioAccessTechnologyHSUPA:
                return .cellular3G
            case CTRadioAccessTechnologyEdge,
            CTRadioAccessTechnologyGPRS:
                return .cellular2G
            case CTRadioAccessTechnologyCDMA1x,
                CTRadioAccessTechnologyCDMAEVDORev0,
                CTRadioAccessTechnologyCDMAEVDORevA,
            CTRadioAccessTechnologyCDMAEVDORevB:
                return .cellular2G
            default:
                return .unknown
            }
        }else{
            switch technology {
            case CTRadioAccessTechnologyLTE:
                return .cellular4G
            case CTRadioAccessTechnologyWCDMA,
                CTRadioAccessTechnologyHSDPA,
            CTRadioAccessTechnologyHSUPA:
                return .cellular3G
            case CTRadioAccessTechnologyEdge,
            CTRadioAccessTechnologyGPRS:
                return .cellular2G
            case CTRadioAccessTechnologyCDMA1x,
                CTRadioAccessTechnologyCDMAEVDORev0,
                CTRadioAccessTechnologyCDMAEVDORevA,
            CTRadioAccessTechnologyCDMAEVDORevB:
                return .cellular2G
            default:
                return .unknown
            }
        }
#else
        return .unknown
#endif
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
