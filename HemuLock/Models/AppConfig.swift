//
//  AppConfig.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import Foundation

struct AppConfig: Codable, Equatable {
    var isExecScript = false
    var activeEvents = [Event.systemLock.tag, Event.systemUnLock.tag]
    var notifyType = Notify.none.tag
    var notifyConfig = NotifyConfig()
    var isNotifyForEvents = true
    var isNotifyForKeepAwake = true
    var isKeepAwakeEnabled = true
    var enabledKeepAwakeOptions: [Int: Bool] = [:]
    var isRecordEvent = false
    var webhookConfig = WebhookConfig()
    var doNotDisturb = DoNotDisturbConfig()

    // Credentials are deliberately excluded from preferences and ordinary backups.
    var credentials = ServiceCredentials()

    private enum CodingKeys: String, CodingKey {
        case isExecScript, activeEvents, notifyType, notifyConfig, isNotifyForEvents
        case isNotifyForKeepAwake, isKeepAwakeEnabled, enabledKeepAwakeOptions
        case isRecordEvent, webhookConfig, doNotDisturb
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isExecScript = try values.decode(Bool.self, forKey: .isExecScript)
        activeEvents = try values.decode([Int].self, forKey: .activeEvents)
        notifyType = try values.decode(Int.self, forKey: .notifyType)
        notifyConfig = try values.decode(NotifyConfig.self, forKey: .notifyConfig)
        isNotifyForEvents = try values.decodeIfPresent(Bool.self, forKey: .isNotifyForEvents) ?? true
        isNotifyForKeepAwake = try values.decodeIfPresent(Bool.self, forKey: .isNotifyForKeepAwake) ?? true
        isKeepAwakeEnabled = try values.decodeIfPresent(Bool.self, forKey: .isKeepAwakeEnabled) ?? true
        enabledKeepAwakeOptions = try values.decodeIfPresent([Int: Bool].self, forKey: .enabledKeepAwakeOptions) ?? [:]
        isRecordEvent = try values.decodeIfPresent(Bool.self, forKey: .isRecordEvent) ?? false
        webhookConfig = try values.decodeIfPresent(WebhookConfig.self, forKey: .webhookConfig) ?? WebhookConfig()
        doNotDisturb = try values.decodeIfPresent(DoNotDisturbConfig.self, forKey: .doNotDisturb) ?? DoNotDisturbConfig()
        guard Notify(rawValue: notifyType) != nil || notifyType == 2, webhookConfig.timeout > 0 else {
            throw CocoaError(.coderReadCorrupt)
        }
    }

    var requiresCredentials: Bool {
        switch notifyType {
        case Notify.bark.tag:
            return (credentials.barkKey ?? "").isEmpty
        case Notify.pushover.tag:
            return (credentials.pushoverToken ?? "").isEmpty || (credentials.pushoverUser ?? "").isEmpty
        default:
            return false
        }
    }

    mutating func toggleEvent(_ tag: Int) {
        if activeEvents.contains(tag) {
            activeEvents.removeAll { $0 == tag }
        } else {
            activeEvents.append(tag)
        }
    }
}
