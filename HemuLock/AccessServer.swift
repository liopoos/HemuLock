//
//  AccessServer.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/2.
//

@preconcurrency import CFNetwork
import Foundation
import Logging
import Network
import Observation

@MainActor @Observable
final class AccessServer {
    enum State: String {
        case stopped = "ACCESS_STOPPED"
        case starting = "ACCESS_STARTING"
        case running = "ACCESS_RUNNING"
        case portInUse = "ACCESS_PORT_IN_USE"
        case failed = "ACCESS_FAILED"
    }

    private let logger = LogManager.shared.logger(for: "AccessServer")
    private var config = AccessConfig()
    private var token: UUID?
    private var listener: NWListener?
    private var connections: [NWConnection] = []
    private var lockedAt: Date?
    private(set) var state = State.stopped

    func recordLockTime(_ time: Date?) {
        lockedAt = time
    }

    func configure(_ config: AccessConfig, token: UUID?) {
        self.token = token
        guard self.config != config || state == .failed else { return }
        self.config = config
        if !config.isEnabled || listener != nil {
            // NWListener releases the port asynchronously. Rebind only after .cancelled.
            cancelListener()
        } else {
            start()
        }
    }

    private func start() {
        guard config.isEnabled else { return }
        guard token != nil, let port = NWEndpoint.Port(rawValue: config.port) else {
            state = .failed
            return
        }
        let parameters = NWParameters.tcp
        if config.allowsLAN {
            parameters.acceptLocalOnly = true
        } else {
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        }
        do {
            let server = try NWListener(using: parameters, on: config.allowsLAN ? port : .any)
            listener = server
            state = .starting
            server.stateUpdateHandler = { [weak self, weak server] update in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server else { return }
                    switch update {
                    case .ready: self.state = .running
                    case .failed(let error), .waiting(let error): self.fail(error)
                    case .cancelled:
                        self.listener = nil
                        self.start()
                    default: break
                    }
                }
            }
            server.newConnectionHandler = { [weak self, weak server] connection in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server else { return connection.cancel() }
                    self.accept(connection)
                }
            }
            server.start(queue: .main)
        } catch {
            fail(error)
        }
    }

    private func cancelListener() {
        listener?.cancel()
        connections.forEach { $0.cancel() }
        connections.removeAll()
        state = .stopped
    }

    private func fail(_ error: Error) {
        cancelListener()
        listener = nil
        guard config.isEnabled else { return }
        state = (error as? NWError) == .posix(.EADDRINUSE) ? .portInUse : .failed
        logger.error("Access listener failed: \(error)")
    }

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed, .cancelled:
                    self?.connections.removeAll { $0 === connection }
                default: break
                }
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak connection] in connection?.cancel() }
        let request = CFHTTPMessageCreateEmpty(nil, true).takeRetainedValue()
        receive(connection, request: request, remaining: 16 * 1024)
    }

    private func receive(_ connection: NWConnection, request: CFHTTPMessage, remaining: Int) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { [weak self] data, _, done, error in
            MainActor.assumeIsolated {
                guard let self, let token = self.token, error == nil, let data, !data.isEmpty else {
                    return connection.cancel()
                }
                let response: Data
                if !CFHTTPMessageAppendBytes(request, Array(data), data.count) {
                    response = AccessAPI.reply("400 Bad Request")
                } else if CFHTTPMessageIsHeaderComplete(request) {
                    response = AccessAPI.response(to: request, token: token, lockedAt: self.lockedAt)
                } else if data.count == remaining {
                    response = AccessAPI.reply("431 Request Header Fields Too Large")
                } else if done {
                    response = AccessAPI.reply("400 Bad Request")
                } else {
                    return self.receive(connection, request: request, remaining: remaining - data.count)
                }
                connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
    }
}
