//
//  LogManager.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/2.
//

import Foundation
import Logging

final class LogManager {
    static let shared = LogManager()

    private let logsDirectory = AppInfoHelper.shared.logsDirectory

    private init() {
        let writer = DailyLogWriter(directory: logsDirectory)
        LoggingSystem.bootstrap { label in
            let file = FileLogHandler(label: label, writer: writer)
            #if DEBUG
            return MultiplexLogHandler([file, StreamLogHandler.standardOutput(label: label)])
            #else
            return file
            #endif
        }
    }

    func logger(for label: String) -> Logger {
        Logger(label: "\(AppInfoHelper.shared.bundleIdentifier).\(label)")
    }

    func getLogsDirectory() -> URL { logsDirectory }
}
