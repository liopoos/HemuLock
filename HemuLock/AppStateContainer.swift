//
//  AppStateContainer.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import Foundation
import Observation
import ServiceManagement
import UserNotifications

@MainActor let appState = AppStateContainer()

@MainActor @Observable
final class AppStateContainer {
    let autoLock = AutoLockMonitor()
    let accessServer = AccessServer()

    var isAccessEnabled: Bool {
        get { appConfig.access.isEnabled }
        set {
            var config = appConfig
            if newValue && config.credentials.accessToken == nil {
                config.credentials.accessToken = UUID()
            }
            config.access.isEnabled = newValue
            appConfig = config
        }
    }

    var isAutoLockEnabled: Bool {
        get { appConfig.autoLock.isEnabled }
        set {
            appConfig.autoLock.isEnabled = newValue
            if newValue { autoLock.prepareBluetooth() }
        }
    }

    var appConfig: AppConfig {
        didSet {
            if oldValue.autoLock != appConfig.autoLock {
                autoLock.configure(appConfig.autoLock)
            }
            if oldValue.isKeepAwakeEnabled && !appConfig.isKeepAwakeEnabled {
                KeepAwakeManager.shared.stop()
            }
            if oldValue.access != appConfig.access || oldValue.credentials.accessToken != appConfig.credentials.accessToken {
                accessServer.configure(appConfig.access, token: appConfig.credentials.accessToken)
            }
            persist()
        }
    }

    private(set) var loginStatus = SMAppService.mainApp.status
    private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    private(set) var recentRecords: [Record] = []
    private(set) var historyRevision = 0
    var historyError: String?
    var settingsError: String?
    var feedback: String?
    @ObservationIgnored private var persisted: AppConfig?

    init() {
        do {
            let loaded = try DefaultsManager.shared.load()
            appConfig = loaded.config
            persisted = loaded.config
            if loaded.retiredService { feedback = "SERVICE_RETIRED".localized }
        } catch {
            appConfig = AppConfig()
            settingsError = "CONFIG_LOAD_FAILED".localized
        }
        autoLock.configure(appConfig.autoLock)
        accessServer.configure(appConfig.access, token: appConfig.credentials.accessToken)
    }

    private func persist() {
        // Never overwrite unreadable data with defaults after a failed migration.
        guard let persisted else { return }
        do {
            try DefaultsManager.shared.save(appConfig, previous: persisted)
            self.persisted = appConfig
            settingsError = nil
        } catch {
            settingsError = "CONFIG_SAVE_FAILED".localized
        }
    }

    func commit(_ draft: inout ServiceCredentials) {
        guard draft != ServiceCredentials() else { return }
        appConfig.credentials.merge(draft)
        draft = ServiceCredentials()
    }

    func refreshLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        defer { refreshLoginStatus() }
        do {
            if enabled {
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                } else {
                    try service.register()
                }
            } else {
                try service.unregister()
            }
        } catch {
            feedback = "LOGIN_FAILED".localized
        }
    }

    func refreshNotifications(request: Bool = false) async {
        let notifications = SystemNotificationManager.shared
        if request {
            do { try await notifications.requestAuthorization() }
            catch { feedback = "PERMISSION_FAILED".localized }
        }
        notificationStatus = await notifications.status()
    }

    func refreshHistory() async {
        do {
            let repository = RecordRepository.shared
            recentRecords = try await repository.recent()
            historyError = try await repository.usingLegacyDatabase() ? "DATABASE_FALLBACK".localized : nil
            historyRevision += 1
        } catch {
            historyError = "HISTORY_ERROR".localized
        }
    }

    func testNotification() async -> String {
        do {
            try await NotifyManager.shared.send(.test, config: appConfig)
            return "TEST_SUCCESS".localized
        } catch {
            return ((error as? NotifyError)?.message ?? "REQUEST_ERROR").localized
        }
    }
}
