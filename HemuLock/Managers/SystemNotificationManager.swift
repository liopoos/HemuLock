//
//  SystemNotificationManager.swift
//  HemuLock
//
//  Created by hades on 2025/12/28.
//

import Foundation
import Logging
import UserNotifications

final class SystemNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = SystemNotificationManager()
    private let logger = LogManager.shared.logger(for: "SystemNotificationManager")
    private let center = UNUserNotificationCenter.current()

    func status() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
    }

    func reportFailure(_ error: Error) async {
        let message = (error as? NotifyError)?.message ?? "REQUEST_ERROR"
        await send(message.localized)
    }

    func send(_ message: String) async {
        guard await status() == .authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = AppInfoHelper.shared.appName
        content.body = message
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        } catch {
            logger.error("Unable to deliver local notification")
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
