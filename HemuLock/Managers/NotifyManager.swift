//
//  NotifyManager.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import Foundation

enum NotificationContent: Sendable {
    case event(Event, Date)
    case keepAwake(String)
    case test

    var message: String {
        switch self {
        case .event(let event, _): event.name.localized
        case .keepAwake(let message): message
        case .test: "NOTIFY_TEST_MESSAGE".localized
        }
    }
}

final class NotifyManager {
    static let shared = NotifyManager()

    private struct Receipt: Decodable {
        let status: Int?
        let code: Int?
    }

    func send(_ content: NotificationContent, config: AppConfig) async throws {
        if config.notifyType == Notify.webhook.tag {
            return try await WebhookManager.shared.send(content, config: config.webhookConfig)
        }

        let title = Host.current().localizedName.map { $0 + "NOTIFY_MESSAGE_TITLE_DEVICE".localized }
            ?? "NOTIFY_MESSAGE_TITLE".localized
        var request = try NotifyAPI.request(title: title, message: content.message, config: config)
        request.setValue("hemulock", forHTTPHeaderField: "x-source")
        let data = try await HTTPClient.send(request)
        let receipt = try JSONDecoder().decode(Receipt.self, from: data)
        let accepted = config.notifyType == Notify.bark.tag ? receipt.code == 200 : receipt.status == 1
        guard accepted else { throw NotifyError.requestFailed }
    }
}

enum HTTPClient {
    private static let session = URLSession(configuration: .ephemeral)

    @discardableResult
    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NotifyError.requestFailed
        }
        return data
    }
}
