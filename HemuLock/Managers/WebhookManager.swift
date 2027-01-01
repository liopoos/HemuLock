//
//  WebhookManager.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/1.
//

import Foundation

final class WebhookManager {
    static let shared = WebhookManager()

    func send(_ content: NotificationContent, config: WebhookConfig) async throws {
        let request = try WebhookAPI.request(content, config: config)
        try await HTTPClient.send(request)
    }
}
