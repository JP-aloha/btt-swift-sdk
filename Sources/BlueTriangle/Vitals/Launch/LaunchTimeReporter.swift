//
//  LaunchTimeReporter.swift
//  
//
//  Created by Ashok Singh on 08/05/24.
//

import Foundation
import Combine

class LaunchTimeReporter : ObservableObject {
    
    private var cancellables = Set<AnyCancellable>()
    
    private let session: SessionProvider
    private let uploader: Uploading
    private let logger: Logging
    private let monitor : LaunchTimeMonitor
    init(using session: @escaping SessionProvider,
         uploader: Uploading,
         logger: Logging ,
         monitor : LaunchTimeMonitor) {
        self.monitor    = monitor
        self.logger     = logger
        self.uploader   = uploader
        self.session    = session
        self.start()
    }
    
    func start(){
        self.registerLaunchEvent()
        self.monitor.start()
        logger.info("Setup to receive launch event")
    }
    
    private func registerLaunchEvent() {
        self.monitor.launchEventPublisher
            .receive(on: DispatchQueue.main)
            .sink { event in
                if let event = event{
                    switch event {
                    case .cold(let date, let duration, let rate):
                        self.logger.info("Received cold launch at \(date)")
                        self.uploadReports(BTTEvents.coldLaunch, date, duration, rate)
                    case .hot(let date, let duration, let rate):
                        self.logger.info("Received hot launch at \(date)")
                        self.uploadReports(BTTEvents.hotLaunch, date, duration, rate)
                    }
                }
            }.store(in: &self.cancellables)
    }
    
    func stop(){
        self.monitor.stop()
        self.cancellables.forEach { cancellable in
            cancellable.cancel()
        }
        self.cancellables.removeAll()
    }
    
    private func uploadReports(_ event : BTTEvent, _ time : Date, _ duration : TimeInterval, _ confidenceRate: Int32) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                guard let strongSelf = self, let session = strongSelf.session() else {
                    return
                }
                #if DEBUG
                // Debug builds only: never compiled into a release (production) build.
                strongSelf.logger.info("Session uploadReports: \(session.sessionID)")
                #endif
                let groupName = Constants.launchTimePageGroup
                let trafficSegmentName = Constants.launchTimeTrafficSegment
                let timeMS = time.timeIntervalSince1970.milliseconds
                let durationMS = duration.milliseconds
                
                let timerRequest = try strongSelf.makeTimerRequest(session: session,
                                                                   time: timeMS,
                                                                   duration: durationMS,
                                                                   pageName: event.defaultPageName,
                                                                   pageGroup: groupName,
                                                                   trafficSegment: trafficSegmentName,
                                                                   event: event,
                                                                   confidenceRate: confidenceRate)
                strongSelf.uploader.send(request: timerRequest)
                strongSelf.logger.info("Launch time reported at \(time)")
            } catch {
                self?.logger.error(error.localizedDescription)
            }
        }
    }
    
    private func makeTimerRequest(session: Session, time : Millisecond, duration : Millisecond , pageName: String, pageGroup : String, trafficSegment : String, event : BTTEvent, confidenceRate: Int32) throws -> Request {
        let page = Page(pageName: pageName , pageType: pageGroup)
        let timer = PageTimeInterval(startTime: time, interactiveTime: 0, pageTime: duration)
        var nativeAppProperties : NativeAppProperties? = .nstEmpty
        nativeAppProperties?.eventId = event.id
        nativeAppProperties?.confidenceRate = confidenceRate
        nativeAppProperties?.configKey = BlueTriangle.configuration.configKey
        let customMetrics = session.customVarriables(logger: logger)
        let model = TimerRequest(session: session,
                                 page: page,
                                 timer: timer,
                                 customMetrics: customMetrics,
                                 trafficSegmentName: trafficSegment,
                                 nativeAppProperties: nativeAppProperties)
        return try Request(method: .post,
                           url: Constants.timerEndpoint,
                           model: model)
    }
    
    deinit {
        stop()
    }
}

