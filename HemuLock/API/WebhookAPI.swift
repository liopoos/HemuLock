//
//  WebhookAPI.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/1.
//

import Foundation

enum WebhookAPI {
    static func request(_ content: NotificationContent, config webhook: WebhookConfig) throws -> URLRequest {
        guard let url = URL(string: webhook.url),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              url.host != nil else { throw NotifyError.invalidConfig }

        let payload = WebhookPayload(content, includeSystemInfo: webhook.includeSystemInfo)
        var request = URLRequest(url: url, timeoutInterval: webhook.timeout)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(payload)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let version = AppInfoHelper.shared.appVersion
        request.setValue("HemuLock/\(version)", forHTTPHeaderField: "User-Agent")
        request.setValue(version, forHTTPHeaderField: "X-HemuLock-Version")
        return request
    }
}
