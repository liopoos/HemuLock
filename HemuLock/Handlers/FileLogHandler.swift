//
//  FileLogHandler.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/2.
//

import Foundation
import Logging

struct FileLogHandler: LogHandler {
    let label: String
    let writer: DailyLogWriter
    var logLevel: Logger.Level = .info
    var metadata: Logger.Metadata = [:]

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { metadata[key] }
        set { metadata[key] = newValue }
    }

    func log(level: Logger.Level, message: Logger.Message, metadata: Logger.Metadata?,
             source: String, file: String, function: String, line: UInt) {
        let fields = self.metadata.merging(metadata ?? [:]) { _, new in new }
        let suffix = fields.isEmpty ? "" : " \(fields)"
        writer.append("[\(level)] [\(label)] \(message)\(suffix)")
    }
}

// All labels share a single file offset. Only the serial queue touches the handle.
final class DailyLogWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "HemuLock.fileLog", qos: .utility)
    private let directory: URL
    private var handle: FileHandle?
    private var day = ""

    init(directory: URL) {
        self.directory = directory
    }

    func append(_ message: String, at date: Date = Date()) {
        queue.async {
            do {
                let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
                if self.day != day { try self.rotate(to: day, date: date) }
                let line = "\(date.ISO8601Format()) \(message)\n"
                try self.handle?.write(contentsOf: Data(line.utf8))
            } catch {
                NSLog("HemuLock: unable to write log")
            }
        }
    }

    private func rotate(to day: String, date: Date) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(component: "hemulock-\(day).log")
        if !files.fileExists(atPath: file.path) { try Data().write(to: file) }
        let next = try FileHandle(forWritingTo: file)
        try next.seekToEnd()
        handle = next
        self.day = day

        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: date) ?? date
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "'hemulock-'yyyy-MM-dd'.log'"
        for url in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            if let logDate = formatter.date(from: url.lastPathComponent), logDate < cutoff {
                try? files.removeItem(at: url)
            }
        }
    }
}
