//
//  NotifyConfig.swift
//  HemuLock
//
//  Created by hades on 2021/4/1.
//

import Foundation

struct NotifyConfig: Codable, Equatable {
    struct Pushover: Codable, Equatable {
        var device = ""
    }

    struct Bark: Codable, Equatable {
        var server = ""
        var critical = false

        var normalizedServer: String { Self.host(server) }

        init() {}

        private enum CodingKeys: CodingKey { case server, critical }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            server = Self.host(try values.decodeIfPresent(String.self, forKey: .server) ?? "")
            critical = try values.decodeIfPresent(Bool.self, forKey: .critical) ?? false
        }

        private static func host(_ input: String) -> String {
            let address = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "^https?://", with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let path = address.firstIndex(of: "/") ?? address.endIndex
            return address[..<path].lowercased() + address[path...]
        }
    }

    var pushover = Pushover()
    var bark = Bark()

    init() {}

    private enum CodingKeys: CodingKey { case pushover, bark }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        pushover = try values.decodeIfPresent(Pushover.self, forKey: .pushover) ?? Pushover()
        bark = try values.decodeIfPresent(Bark.self, forKey: .bark) ?? Bark()
    }
}

struct ServiceCredentials: Codable, Equatable {
    var pushoverToken: String?
    var pushoverUser: String?
    var barkKey: String?
    var serverCatKey: String?
    var accessToken: UUID?

    mutating func merge(_ incoming: Self) {
        pushoverToken = incoming.pushoverToken ?? pushoverToken
        pushoverUser = incoming.pushoverUser ?? pushoverUser
        barkKey = incoming.barkKey ?? barkKey
        serverCatKey = incoming.serverCatKey ?? serverCatKey
        accessToken = incoming.accessToken ?? accessToken
    }
}
