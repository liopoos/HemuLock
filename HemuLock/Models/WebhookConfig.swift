//
//  WebhookConfig.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/1.
//

import Foundation

struct WebhookConfig: Codable, Equatable {
    var url = ""

    /// HTTP timeout in seconds
    var timeout: TimeInterval = 10.0
    
    /// Include system info in payload
    var includeSystemInfo: Bool = true
    
    enum CodingKeys: String, CodingKey {
        case url, timeout, includeSystemInfo
    }
    
    init() {}
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        timeout = try container.decodeIfPresent(TimeInterval.self, forKey: .timeout) ?? 10.0
        includeSystemInfo = try container.decodeIfPresent(Bool.self, forKey: .includeSystemInfo) ?? true
    }
}

// MARK: - Webhook Payload Structure
struct WebhookPayload: Codable {
    let event: String
    let timestamp: String
    let message: String?
    let device: DeviceInfo?
    
    struct DeviceInfo: Codable {
        let hostname: String
        let username: String
        let osVersion: String
        
        static func current() -> DeviceInfo {
            let processInfo = ProcessInfo.processInfo
            return DeviceInfo(
                hostname: processInfo.hostName,
                username: NSUserName(),
                osVersion: processInfo.operatingSystemVersionString
            )
        }
    }
    
    init(_ content: NotificationContent, includeSystemInfo: Bool) {
        let date: Date
        switch content {
        case .event(let source, let time):
            event = source.rawValue
            date = time
            message = nil
        case .keepAwake(let text):
            event = "KEEP_AWAKE"
            date = Date()
            message = text
        case .test:
            event = "TEST"
            date = Date()
            message = content.message
        }
        timestamp = ISO8601DateFormatter().string(from: date)
        self.device = includeSystemInfo ? DeviceInfo.current() : nil
    }
}
