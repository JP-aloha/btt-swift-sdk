//
//  NetworkMonitor.swift
//  
//  Created by Ashok Singh on 13/10/23
//  Copyright © 2023 Blue Triangle. All rights reserved.
//

import Network
import Foundation
import Combine

indirect enum NetworkState : CustomStringConvertible, Equatable{
    case wifi
    case cellular(NetworkType)
    case ethernet
    case other
    case offline
    
    var description: String {
        switch self {
        case .wifi:
            return "WiFi"
        case .cellular(let type):
            return type.description
        case .ethernet:
            return "Ethernet"
        case .other:
            return "Other"
        case .offline:
            return "Offline"
        }
    }
}

protocol NetworkStateMonitorProtocol{
    var state : CurrentValueSubject<NetworkState?, Never> { get}
    var networkSource : CurrentValueSubject<String?, Never> { get}
    func stop()
}

protocol NetworkPathMonitorProtocol{
    var pathUpdateHandler: (@Sendable (_ newPath: NWPath) -> Void)? { get set}
    func start(queue: DispatchQueue)
    func cancel()
}

extension NWPathMonitor : NetworkPathMonitorProtocol{}

class NetworkStateMonitor : NetworkStateMonitorProtocol{
    var state: CurrentValueSubject<NetworkState?, Never> = .init(nil)
    var networkSource: CurrentValueSubject<String?, Never> = .init(nil)
    private var monitor : NetworkPathMonitorProtocol
    private let logger : Logging
    private let telephony : NetworkTelephonyProtocol
    private var lastNetworkState: NetworkState?
    
    init(_ logger : Logging, _ monitor : NetworkPathMonitorProtocol = NWPathMonitor(),_ telephony : NetworkTelephonyProtocol = NetworkTelephonyHandler()) {
        
        self.logger = logger
        self.monitor = monitor
        self.telephony = telephony
        self.monitor.pathUpdateHandler = { [weak self] path  in
            if let self = self{
                let networkState = self.extractState(path: path)
                if networkState !=  self.state.value{
                    self.updateNetworkState(networkState)
                    self.logger.debug("Network state changed to \(networkState.description.lowercased())")
                }
            }
        }
        
        self.monitor.start(queue: DispatchQueue.global(qos: .default))
        
        self.logger.debug("Network state monitoring started.")
    }
    
    func stop(){
        self.monitor.cancel()
        self.telephony.removeObserver()
    }
    
    private func updateNetworkState(_ state : NetworkState){
        switch state {
        case .cellular(_):
            let technology = telephony.getNetworkTechnology()
            self.networkSource.send(technology)
         default:
            self.networkSource.send(nil)
        }
        self.state.send(state)
        BlueTriangle.collectBreadcrumb(NetworkStateEvent())
    }
    
    private func extractState(path: NWPath) -> NetworkState{
        
        if path.status != .satisfied{
            return  .offline
        }
        else if path.usesInterfaceType(.cellular) {
            let networkType = telephony.getNetworkType()
            return  .cellular(networkType)
        }
        else if path.usesInterfaceType(.wifi) {
            return  .wifi
        }
        else if path.usesInterfaceType(.wiredEthernet) {
            return  .ethernet
        }
        else{
            return  .other
        }
    }
    
    private func observeNetworkType(){
        self.telephony.observeNetworkType { [weak self] source in
            if let self = self{
                if let networkState = self.lastNetworkState {
                    switch networkState {
                    case .cellular(_):
                        let networkState = NetworkState.cellular(telephony.getNetworkType())
                        if networkState !=  self.state.value{
                            self.updateNetworkState(networkState)
                        }
                    default:
                        break
                    }
                }
            }
        }
    }
    
    deinit {
        monitor.cancel()
    }
}

