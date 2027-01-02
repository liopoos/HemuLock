//
//  DefaultsManager.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import Foundation
import Logging

final class DefaultsManager {
    static let shared = DefaultsManager()

    private let logger = LogManager.shared.logger(for: "DefaultsManager")
    private let defaults: UserDefaults
    private let credentialsURL: URL
    private let key = "app_config_v3"
    private let legacyKey = "app_config"

    init(defaults: UserDefaults = .standard, directory: URL = AppInfoHelper.shared.appSupportDirectory) {
        self.defaults = defaults
        credentialsURL = directory.appending(path: "Credentials/credentials.json")
    }

    func load() throws -> (config: AppConfig, retiredService: Bool) {
        if let data = defaults.data(forKey: key) {
            let backup = try withDiagnostics("Decode settings") {
                try JSONDecoder().decode(ConfigurationBackup.self, from: data)
            }
            return (try loadSettings(backup), false)
        }
        guard let legacy = defaults.data(forKey: legacyKey) else { return (AppConfig(), false) }
        let backup = try withDiagnostics("Decode legacy settings") {
            try JSONDecoder().decode(ConfigurationBackup.self, from: legacy)
        }
        let config = backup.restoring(over: AppConfig())
        try save(config, previous: nil)
        defaults.removeObject(forKey: legacyKey)
        return (config, backup.settings.notifyType == 2)
    }

    func save(_ config: AppConfig, previous: AppConfig?) throws {
        if config.credentials != (previous?.credentials ?? ServiceCredentials()) {
            try withDiagnostics("Save credentials") { try writeCredentials(config.credentials) }
        }
        try withDiagnostics("Save settings") { try writeSettings(config) }
    }

    private func loadSettings(_ backup: ConfigurationBackup) throws -> AppConfig {
        var config = backup.settings
        guard FileManager.default.fileExists(atPath: credentialsURL.path) else { return config }
        let stored = try withDiagnostics("Load credentials") { try readCredentials() }
        config.credentials = stored.services
        guard let url = stored.legacyWebhookURL else { return config }

        // If cleanup was interrupted, the newer settings already have the authoritative URL.
        if backup.version == 1 {
            config.webhookConfig.url = url
            try withDiagnostics("Migrate settings") { try writeSettings(config) }
        }
        try withDiagnostics("Migrate credentials") { try writeCredentials(stored.services) }
        return config
    }

    private func withDiagnostics<T>(_ stage: String, _ operation: () throws -> T) rethrows -> T {
        do {
            return try operation()
        } catch {
            let failure = error as NSError
            logger.error("\(stage) failed, domain=\(failure.domain), code=\(failure.code)")
            throw error
        }
    }

    private func writeSettings(_ config: AppConfig) throws {
        let data = try JSONEncoder().encode(ConfigurationBackup(config))
        defaults.set(data, forKey: key)
        guard defaults.data(forKey: key) == data else { throw CocoaError(.fileWriteUnknown) }
    }

    private func readCredentials() throws -> StoredCredentials {
        try JSONDecoder().decode(StoredCredentials.self, from: Data(contentsOf: credentialsURL))
    }

    private func writeCredentials(_ credentials: ServiceCredentials) throws {
        let files = FileManager.default
        let folder = credentialsURL.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temporary = folder.appending(component: UUID().uuidString)
        let data = try JSONEncoder().encode(credentials)
        guard files.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { try? files.removeItem(at: temporary) }
        if files.fileExists(atPath: credentialsURL.path) {
            _ = try files.replaceItemAt(credentialsURL, withItemAt: temporary, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: temporary, to: credentialsURL)
        }
        guard try readCredentials().services == credentials else { throw CocoaError(.fileWriteUnknown) }
    }
}
