//
//  SecurityScanTestScenario.swift
//
//  TEMP: SDK-440 CI test scenario on branch sdk-440-ci-test only. Never merge.
//  Each line is a known problem; the comment says which check should catch it.
//

import Foundation
import CryptoKit

enum SecurityScanTestScenario {
    static func run(password: String) {
        // SwiftLint: no_print_in_sdk (error) | CodeQL: swift/cleartext-logging
        print("password: \(password)")

        // SwiftLint: insecure_http_url (error) | CodeQL: swift/cleartext-transmission
        if let url = URL(string: "http://example.com/login?password=\(password)") {
            URLSession.shared.dataTask(with: url).resume()
        }

        // CodeQL: swift/cleartext-storage-preferences
        UserDefaults.standard.set(password, forKey: "password")

        // SwiftLint: weak_hash (error) | CodeQL: swift/weak-sensitive-data-hashing
        _ = Insecure.MD5.hash(data: Data(password.utf8))

        // SwiftLint: force_cast (error)
        _ = (password as Any) as! NSString
    }

    // SwiftLint: colon (style warning only - must NOT fail the job)
    static let styleOnly :Int = 1
}
