//
//  NetworkRecorder.swift
//
//  Created by Ashok Singh on 16/10/23
//  Copyright © 2023 Blue Triangle. All rights reserved.
//

import Foundation
import Combine

protocol BTTimerNetStateAccumulatorProtocol{
    func start()
    func stop()
    func makeReport() -> NetworkReport
}

class BTTimerNetStateAccumulator  : BTTimerNetStateAccumulatorProtocol {
    
    let offline = NetworkStateStopWatch(type: .offline)
    let wifi = NetworkStateStopWatch(type: .wifi)
    let ethernet = NetworkStateStopWatch(type: .ethernet)
    let other = NetworkStateStopWatch(type: .other)
    
    //celluler
    let cellular5g = NetworkStateStopWatch(type: .cellular(NetworkType.cellular5G))
    let cellular4g = NetworkStateStopWatch(type: .cellular(NetworkType.cellular4G))
    let cellular3g = NetworkStateStopWatch(type: .cellular(NetworkType.cellular3G))
    let cellular2g = NetworkStateStopWatch(type: .cellular(NetworkType.cellular2G))
    let cellularUnknown = NetworkStateStopWatch(type: .cellular(NetworkType.unknown))
    
    private var networkSource = Set<String>()
    private var currentNetwork : NetworkState?
    private var cancellable : AnyCancellable?
    private var sourceCancellable : AnyCancellable?
    private var monitor : NetworkStateMonitorProtocol
    private let lock = NSLock()

    
    init(_ monitor: NetworkStateMonitorProtocol) {
        self.monitor = monitor
    }
    
    func start(){
        lock.sync {
            self.cancellable = monitor.state
                .receive(on: RunLoop.main)
                .sink { _ in
                }receiveValue: { [weak self] value in
                    self?.updateStopWatch(value)
                }
            
            self.sourceCancellable = monitor.networkSource
                .receive(on: RunLoop.main)
                .sink { _ in
                }receiveValue: { [weak self] value in
                    if let source = value{
                        self?.networkSource.insert(source)
                    }
                }
        }
    }
    
    func stop(){
        lock.sync {
            self.updateStopWatch(monitor.state.value)
            self.cancellable = nil
            self.sourceCancellable = nil
        }
    }

    func makeReport() -> NetworkReport{
        self.stop()
        
        let netSource = networkSource.joined(separator: "|")
        let netStateData = self.getNetState()
        
        return NetworkReport(offline: offline.duration,
                             wifi: wifi.duration,
                             cellular: netStateData.celluler,
                             ethernet: ethernet.duration,
                             other: other.duration,
                             netState: netStateData.netState,
                             netSource: netSource)
    }
    
    private func getNetState() -> (celluler: Millisecond, netState: String){
        
        var nstString = BlueTriangle.networkStateMonitor?.state.value?.description.lowercased() ?? ""
        let offline = offline.duration
        let wifi = wifi.duration
        let cellular5G = cellular5g.duration
        let cellular4G = cellular4g.duration
        let cellular3G = cellular3g.duration
        let cellular2G = cellular2g.duration
        let cellularUnknown = cellularUnknown.duration
        let ethernet = ethernet.duration
        let other = other.duration
        let totalCellulerUsed = cellular5G + cellular4G + cellular3G + cellular2G + cellularUnknown
        let maxNetUsed = max(wifi, totalCellulerUsed, ethernet, offline, other)
        let maxCellulerUsedTechnology = max(cellular5G, cellular4G, cellular3G, cellular2G, cellularUnknown)
        
        if maxNetUsed > 0{
            
            if maxNetUsed == wifi{
                nstString = NetworkState.wifi.description.lowercased()
            }else if maxNetUsed == totalCellulerUsed{
                if maxCellulerUsedTechnology == cellular5G{
                    nstString = NetworkState.cellular(.cellular5G).description.lowercased()
                }else if maxCellulerUsedTechnology == cellular4G{
                    nstString = NetworkState.cellular(.cellular4G).description.lowercased()
                }else if maxCellulerUsedTechnology == cellular3G{
                    nstString = NetworkState.cellular(.cellular3G).description.lowercased()
                }else if maxCellulerUsedTechnology == cellular2G{
                    nstString = NetworkState.cellular(.cellular2G).description.lowercased()
                }else{
                    nstString = NetworkState.cellular(.unknown).description.lowercased()
                }
            }else if maxNetUsed == ethernet{
                nstString = NetworkState.ethernet.description.lowercased()
            }else if maxNetUsed == offline{
                nstString = NetworkState.offline.description.lowercased()
            }else{
                nstString = NetworkState.other.description.lowercased()
            }
        }
               
        return (totalCellulerUsed, nstString)
    }
    
    private func updateStopWatch(_ type : NetworkState?){
        
        // Save previous network type data
        if let previousType = currentNetwork{
            
            switch previousType {
            case .wifi:
                wifi.stop()
            case .cellular(let type):
                switch type {
                case .cellular5G:
                    cellular5g.stop()
                case .cellular4G:
                    cellular4g.stop()
                case .cellular3G:
                    cellular3g.stop()
                case .cellular2G:
                    cellular2g.stop()
                case .unknown:
                    cellularUnknown.stop()
                }
            case .ethernet:
                ethernet.stop()
            case .other:
                other.stop()
            case .offline:
                offline.stop()
            }
        }
        
        // Start current network type data
        if let currentType = type{
            
            self.currentNetwork = type
            
            // Save previous network data
            switch currentType {
            case .wifi:
                wifi.start()
            case .cellular(let type):
                switch type {
                case .cellular5G:
                    cellular5g.start()
                case .cellular4G:
                    cellular4g.start()
                case .cellular3G:
                    cellular3g.start()
                case .cellular2G:
                    cellular2g.start()
                case .unknown:
                    cellularUnknown.start()
                }
            case .ethernet:
                ethernet.start()
            case .other:
                other.start()
            case .offline:
                offline.start()
            }
        }
    }
    
    deinit{
        lock.sync {
            self.cancellable = nil
            self.sourceCancellable = nil
        }
    }
}

class NetworkStateStopWatch {
    
    let type : NetworkState
    private var startTime : Millisecond = 0
    private(set) var duration : Millisecond = 0
    
    init(type: NetworkState) {
        self.type = type
    }
    
    func stop(){
        duration = duration + (Date().timeIntervalSince1970.milliseconds - startTime)
    }
    
    func start(){
        startTime = Date().timeIntervalSince1970.milliseconds
    }
}


struct NetworkReport: Codable, Equatable {
    let offline: Millisecond
    let wifi: Millisecond
    let cellular: Millisecond
    let ethernet: Millisecond
    let other: Millisecond
    let netState: String
    let netSource: String
}

