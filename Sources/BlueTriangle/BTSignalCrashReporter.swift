//
//  BTCrashReporter.swift
//
//
//  Created by Ashok Singh on 01/07/24.
//

import Foundation
#if canImport(AppEventLogger)
import AppEventLogger
#endif

struct SignalCrash: Codable {
    var signal: String
    var signo: Int
    var errno: Int
    var sigCode: Int
    var exitValue: Int
    var crashTime: UInt64
    var appVersion: String
    var bttSessionId: String?
    var bttPageName: String?
    var trafficSegment: String
    var pageType: String
    var breadcrumbs: String?

    // JSON keys written by the signal handler (AppEventLogger/SignalHandler.m) - do not change.
    enum CodingKeys: String, CodingKey {
        case signal, signo, errno, breadcrumbs
        case sigCode = "sig_code"
        case exitValue = "exit_value"
        case crashTime = "crash_time"
        case appVersion = "app_version"
        case bttSessionId = "btt_session_id"
        case bttPageName = "btt_page_name"
        case trafficSegment = "trafic_segment"
        case pageType = "page_type"
    }
}

class BTSignalCrashReporter {

    private let directory: String

    private let logger: Logging

    init(
        directory: String,
        logger: Logging
    ) {
        self.directory = directory
        self.logger = logger
    }

    func configureSignalCrashHandling(configuration: CrashReportConfiguration) {
        switch configuration {
        case .nsException:
            savePendingRecordsForStoredCrashes()
        }
    }

    private func savePendingRecordsForStoredCrashes() {
        guard let crashes = try? getAllCrashes() else { return }
        for crash in crashes {
            guard let sessionIdText = crash.bttSessionId, !sessionIdText.isEmpty, let sessionId = UInt64(sessionIdText) else {
                try? removeFile(crash)
                continue
            }
            let pageName = (crash.bttPageName ?? "").isEmpty ? nil : crash.bttPageName
            let trafficSegment = crash.trafficSegment.isEmpty ? nil : crash.trafficSegment
            let pageType = crash.pageType.isEmpty ? nil : crash.pageType
            PendingCrashRecordStore.append(PendingCrashRecord(sessionID: sessionId,
                                                               pageName: pageName,
                                                               trafficSegment: trafficSegment,
                                                               pageType: pageType,
                                                               breadcrumbs: crash.breadcrumbs,
                                                               crashTime: Millisecond(crash.crashTime) * 1000,
                                                               signal: crash.signo))
            try? removeFile(crash)
        }
    }

    func stop(){
        SignalHandler.disableCrashTracking()
        self.removeAllCrashes()
    }
}

extension BTSignalCrashReporter{

    // Parse given file to SignalCrash
    private func readFile(_ fileName : String) throws -> SignalCrash?{
        let decoder = JSONDecoder()
        let url = URL(fileURLWithPath: self.directory)
        let file = File.init(directory: url, name: fileName)
        let persistence = Persistence.init(file: file)
        let data : Data

        if let fileData = try persistence.readData(){
            data = fileData
        }else{
            data = Data()
        }

        return try decoder.decode(SignalCrash.self, from: data)
    }

    private  func getAllCrashes() throws -> [SignalCrash]{

        var crashes = [SignalCrash]()
        let files = try self.getAllFiles()

        for file in files {
            do {
                if let crashData = try self.readFile(file) {
                    crashes.append(crashData)
                }
            } catch is DecodingError {
                logger.error("BlueTriangle:SignalCrashReporter: removing unreadable crash file \(file)")
                try? Persistence(file: File(directory: URL(fileURLWithPath: self.directory), name: file)).clear()
            } catch {
                logger.error("BlueTriangle:SignalCrashReporter: \(error.localizedDescription)")
            }
        }

        return crashes
    }

    private  func getAllFiles() throws -> [String]{

        var fileList = [String]()
        let directory = self.directory

        if let files = try? FileManager.default.contentsOfDirectory(atPath:directory).filter({ name in return name.contains(".bttcrash")}){
            fileList.append(contentsOf: files)
        }

        return fileList
    }

    private  func removeFile(_ crash : SignalCrash) throws{
        let url = URL(fileURLWithPath: self.directory)
        let file = File.init(directory: url, name: "\(crash.crashTime).bttcrash")
        let persistence = Persistence.init(file: file)
        try persistence.clear()
    }

    private  func removeAllCrashes(){
        do{
            let crashes = try self.getAllCrashes()
            for crash in crashes {
                try self.removeFile(crash)
            }
        }catch{
            logger.error("BlueTriangle:SignalCrashReporter: \(error.localizedDescription)")
        }
    }
}
