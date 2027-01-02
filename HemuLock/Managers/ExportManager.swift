//
//  ExportManager.swift
//  HemuLock
//
//  Created by hades on 2025/12/28.
//

import Foundation

// Version 1 stored the URL alongside notification credentials, both on disk and in full backups.
struct StoredCredentials: Decodable {
    let services: ServiceCredentials
    let legacyWebhookURL: String?

    private enum CodingKeys: CodingKey { case webhookURL }

    init(from decoder: Decoder) throws {
        services = try ServiceCredentials(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        legacyWebhookURL = try values.decodeIfPresent(String.self, forKey: .webhookURL)
    }
}

struct ConfigurationBackup: Codable {
    let version: Int
    var settings: AppConfig
    var credentials: ServiceCredentials?
    private var omittedWebhookURL = false

    init(_ config: AppConfig, includeCredentials: Bool = false) {
        version = 2
        settings = config
        credentials = includeCredentials ? config.credentials : nil
    }

    private enum CodingKeys: CodingKey { case version, settings, credentials }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.version) {
            version = try values.decode(Int.self, forKey: .version)
            guard version == 1 || version == 2 else { throw CocoaError(.coderReadCorrupt) }
            settings = try values.decode(AppConfig.self, forKey: .settings)
            let stored = try values.decodeIfPresent(StoredCredentials.self, forKey: .credentials)
            credentials = stored?.services
            if version == 1 {
                if let url = stored?.legacyWebhookURL {
                    settings.webhookConfig.url = url
                } else {
                    omittedWebhookURL = true
                }
            }
        } else {
            version = 0
            settings = try AppConfig(from: decoder)
            let legacy = try LegacyFields(from: decoder)
            if let enabled = legacy.isKeepAwakeTonightEnabled {
                settings.enabledKeepAwakeOptions[KeepAwakePreset.tonight.rawValue] = enabled
            }
            if let enabled = legacy.isKeepAwakeMidnightEnabled {
                settings.enabledKeepAwakeOptions[KeepAwakePreset.midnight.rawValue] = enabled
            }
            credentials = legacy.credentials
        }
    }

    func restoring(over current: AppConfig) -> AppConfig {
        var restored = settings
        // Opening a listener on this Mac requires enabling it locally.
        restored.access.isEnabled = false
        if omittedWebhookURL { restored.webhookConfig.url = current.webhookConfig.url }
        restored.credentials = current.credentials
        if restored.notifyConfig.bark.normalizedServer != current.notifyConfig.bark.normalizedServer {
            restored.credentials.barkKey = nil
        }
        if let credentials { restored.credentials.merge(credentials) }
        if restored.notifyType == 2 { restored.notifyType = Notify.none.tag }
        return restored
    }

    private struct LegacyFields: Decodable {
        struct Services: Decodable {
            struct Pushover: Decodable { let token: String?, user: String? }
            struct Bark: Decodable { let device: String? }
            struct ServerCat: Decodable { let sk: String? }
            let pushover: Pushover?
            let bark: Bark?
            let servercat: ServerCat?
        }
        let notifyConfig: Services
        let isKeepAwakeTonightEnabled: Bool?
        let isKeepAwakeMidnightEnabled: Bool?

        var credentials: ServiceCredentials {
            ServiceCredentials(pushoverToken: notifyConfig.pushover?.token,
                               pushoverUser: notifyConfig.pushover?.user,
                               barkKey: notifyConfig.bark?.device,
                               serverCatKey: notifyConfig.servercat?.sk)
        }
    }
}

final class ExportManager {
    static let shared = ExportManager()

    func exportConfig(_ config: AppConfig, includeCredentials: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(ConfigurationBackup(config, includeCredentials: includeCredentials))
    }

    func importConfig(from url: URL) throws -> ConfigurationBackup {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try JSONDecoder().decode(ConfigurationBackup.self, from: Data(contentsOf: url))
    }
}
