//
//  NotifyAPI.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import Foundation

enum NotifyAPI {
    static func request(title: String, message: String, config: AppConfig) throws -> URLRequest {
        let credentials = config.credentials
        switch config.notifyType {
        case Notify.pushover.tag:
            guard let token = credentials.pushoverToken, !token.isEmpty,
                  let user = credentials.pushoverUser, !user.isEmpty else { throw NotifyError.invalidConfig }
            var request = URLRequest(url: URL(string: "https://api.pushover.net/1/messages.json")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode([
                "token": token, "user": user, "device": config.notifyConfig.pushover.device,
                "title": title, "message": message
            ])
            return request
        case Notify.bark.tag:
            let bark = config.notifyConfig.bark
            guard let key = credentials.barkKey, !key.isEmpty,
                  var url = URL(string: "https://\(NotifyConfig.Bark.host(bark.server))"), url.host != nil,
                  url.query == nil, url.fragment == nil else { throw NotifyError.invalidConfig }
            for part in [key, title, message] { url.append(component: part, directoryHint: .notDirectory) }
            url.append(queryItems: [
                URLQueryItem(name: "group", value: "HemuLock"),
                URLQueryItem(name: "icon", value: "https://s3.bmp.ovh/imgs/2024/11/15/28e3a5070f9b767a.png"),
                URLQueryItem(name: "level", value: bark.critical ? "critical" : ""),
                URLQueryItem(name: "volume", value: "5")
            ])
            return URLRequest(url: url)
        default:
            throw NotifyError.invalidConfig
        }
    }
}
