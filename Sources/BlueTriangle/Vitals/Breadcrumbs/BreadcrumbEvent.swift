//
//  BreadcrumEvent.swift
//  blue-triangle
//
//  Created by Ashok Singh on 25/02/26.
//

import Foundation

protocol BreadcrumbEvent: Codable {
    var timestamp: Millisecond { get }
    var type: BreadcrumbType { get }
    var data: [BreadcrumbKeys: String] { get }
}

extension BreadcrumbEvent {
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: BreadcrumbKeys.self)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(type.rawValue, forKey: .type)
        var dataContainer = container.nestedContainer(keyedBy: BreadcrumbKeys.self, forKey: .data)
        for (key, value) in data {
            try dataContainer.encode(key.limited(value), forKey: key)
        }
    }
}

enum BreadcrumbType: String, Codable {
    case appLifecycle = "app.lifecycle"
    case uiLifecycle = "ui.lifecycle"
    case networkRequest = "network.request"
    case networkState = "network.state"
    case appInstall = "app.install"
    case appUpdate = "app.update"
    case userEvent = "user.event"
    case systemEvent = "system.event"
}

extension BreadcrumbKeys {
    /// The value cut to its key's limit in UTF-8 bytes (200 for a URL, 100 for anything else), keeping the
    /// start and ending in "..." when cut. Cuts only between whole characters, and the result is never
    /// over the limit, however many bytes one character holds.
    func limited(_ value: String) -> String {
        let limit = self == .url ? Constants.Breadcrums.Default.maxURLLength : Constants.Breadcrums.Default.maxValueLength
        guard value.utf8.count > limit else { return value }
        let room = limit - Self.truncationMark.utf8.count
        var bytes = 0
        var end = value.startIndex
        for character in value {
            bytes += character.utf8.count
            if bytes > room { break }
            end = value.index(after: end)
        }
        return value[..<end] + Self.truncationMark
    }

    static let truncationMark = "..."

}

enum BreadcrumbKeys: String, CodingKey, Codable {
    case data
    case timestamp
    case type
    case eventType
    case event
    case className
    case url
    case method
    case statusCode
    case state
    case from
    case toVersion = "to" // Server key stays "to".
    case version
    case action
    case targetClass
    case targetId
    case xPosition = "x" // Server key stays "x".
    case yPosition = "y" // Server key stays "y".

}
