//
//  AccessAPI.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/2.
//

import CFNetwork
import CoreGraphics
import Foundation

@MainActor
enum AccessAPI {
    static let statusPath = "/api/v1/status"
    static let infoPath = "/api/v1/info"

    static func response(to request: CFHTTPMessage, token: UUID, lockedAt: Date?) -> Data {
        let authorization = CFHTTPMessageCopyHeaderFieldValue(request, "Authorization" as CFString)?
            .takeRetainedValue() as String?
        guard authorization == "Bearer \(token.uuidString)" else {
            return reply("401 Unauthorized", header: "WWW-Authenticate: Bearer\r\n")
        }
        guard CFHTTPMessageCopyRequestMethod(request)?.takeRetainedValue() as String? == "GET" else {
            return reply("405 Method Not Allowed", header: "Allow: GET\r\n")
        }
        let url = CFHTTPMessageCopyRequestURL(request)?.takeRetainedValue() as URL?
        switch url?.path(percentEncoded: true) {
        case statusPath:
            return reply("200 OK", json: status(lockedAt: lockedAt))
        case infoPath:
            let process = ProcessInfo.processInfo
            return reply("200 OK", json: [
                "hostname": process.hostName,
                "osVersion": process.operatingSystemVersionString,
                "appVersion": AppInfoHelper.shared.appVersion
            ])
        default:
            return reply("404 Not Found")
        }
    }

    private static func status(lockedAt: Date?) -> [String: Any] {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        // macOS omits this key when unlocked. A missing session is an unknown state.
        let locked = session.map { $0["CGSSessionScreenIsLocked"] as? Bool ?? false }
        let time = locked == true ? lockedAt?.ISO8601Format() : nil
        return [
            "hostname": ProcessInfo.processInfo.hostName,
            "locked": locked as Any,
            "lockedAt": time as Any,
            "keepAwake": KeepAwakeManager.shared.isActive,
            "timestamp": Date().ISO8601Format()
        ]
    }

    static func reply(_ status: String, header: String = "", json: [String: Any]? = nil) -> Data {
        let payload = json ?? ["error": status]
        let body = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        let headers = "HTTP/1.1 \(status)\r\n\(header)Content-Type: application/json\r\n" +
            "Content-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        return Data(headers.utf8) + body
    }
}
