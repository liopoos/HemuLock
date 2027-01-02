//
//  KeepAwakeManager.swift
//  HemuLock
//
//  Created by hades on 2024/1/22.
//

import Foundation
import Logging
import Observation

@Observable @MainActor
final class KeepAwakeManager {
    static let shared = KeepAwakeManager()
    private let logger = LogManager.shared.logger(for: "KeepAwakeManager")

    private var process: Process?
    private(set) var activeOption: KeepAwakeOption?
    private(set) var endDate: Date?
    @ObservationIgnored private var deadlineTimer: Timer?

    private init() {}

    var isActive: Bool {
        return process?.isRunning == true
    }

    var currentPID: Int? {
        guard let p = process, p.isRunning else { return nil }
        return Int(p.processIdentifier)
    }

    var remainingSeconds: Int? {
        guard isActive else { return nil }
        guard let end = endDate else { return nil }
        return max(0, Int(ceil(end.timeIntervalSinceNow)))
    }

    var countdownText: String {
        guard let seconds = remainingSeconds else { return "KEEP_AWAKE_PERMANENT".localized }
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }

    func untilTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return String(format: "KEEP_AWAKE_END_AT_FORMAT".localized, formatter.string(from: date))
    }

    func start(_ option: KeepAwakeOption) {
        guard appState.appConfig.isKeepAwakeEnabled else { return }
        let deadline = option.deadline
        if let deadline, deadline <= Date() { return }
        stop()

        // Bind every child to the app lifetime so it cannot remain after the app exits.
        var arguments = ["-i", "-d", "-w", "\(ProcessInfo.processInfo.processIdentifier)"]
        if let deadline {
            let seconds = max(1, Int(ceil(deadline.timeIntervalSinceNow)))
            arguments += ["-t", "\(seconds)"]
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        p.arguments = arguments
        p.terminationHandler = { [weak self] finishedProcess in
            DispatchQueue.main.async {
                guard let self, self.process === finishedProcess else { return }
                self.stop()
            }
        }

        do {
            try p.run()
            process = p
            activeOption = option
            endDate = deadline
            if let deadline {
                let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                    if Date() >= deadline { MainActor.assumeIsolated { self?.stop() } }
                }
                deadlineTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
            logger.info("caffeinate started: pid=\(p.processIdentifier)")
            sendNotify(message: option.notification)
        } catch {
            logger.error("Failed to start caffeinate: \(error)")
        }
    }

    private func sendNotify(message: String) {
        guard appState.appConfig.notifyType != Notify.none.tag && appState.appConfig.isNotifyForKeepAwake else { return }

        let config = appState.appConfig
        Task {
            do {
                try await NotifyManager.shared.send(.keepAwake(message), config: config)
            } catch {
                logger.error("Keep awake notification failed")
            }
        }
    }

    func stop() {
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        if let p = process, p.isRunning {
            let pid = p.processIdentifier
            p.terminate()
            logger.info("Stopping caffeinate: pid=\(pid)")
        }
        process = nil
        activeOption = nil
        endDate = nil
    }
}
