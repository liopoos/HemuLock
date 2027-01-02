//
//  SQLiteManager.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import Foundation
import SQLite

struct SQLiteManager {
    let database: Connection
    let directory: URL
    let usingLegacyDatabase: Bool

    init(support: URL = AppInfoHelper.shared.appSupportDirectory, documents: URL = .documentsDirectory) throws {
        let files = FileManager.default
        let folder = support.appending(path: "Database")
        let destination = folder.appending(path: "hemu_data.sqlite")
        let source = documents.appending(path: "hemu_data.sqlite")
        let needsMigration = !files.fileExists(atPath: destination.path) && files.fileExists(atPath: source.path)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            if needsMigration { try Self.migrate(source, to: destination) }
            database = try Connection(destination.path)
            directory = folder
            usingLegacyDatabase = false
        } catch {
            guard needsMigration else { throw error }
            database = try Connection(source.path)
            directory = documents
            usingLegacyDatabase = true
        }
    }

    private static func migrate(_ source: URL, to destination: URL) throws {
        let temporary = destination.deletingLastPathComponent().appending(component: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            let old = try Connection(source.path, readonly: true)
            let copy = try Connection(temporary.path)
            let backup = try old.backup(usingConnection: copy)
            try backup.step()
            backup.finish()

            guard try copy.scalar("PRAGMA quick_check") as? String == "ok",
                  try recordSummary(old) == recordSummary(copy) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
    }

    private static func recordSummary(_ db: Connection) throws -> [Int64?] {
        let statement = try db.prepare("SELECT count(*), min(id), max(id) FROM record")
        let row = try statement.failableNext()
        return row?.map { $0 as? Int64 } ?? []
    }
}
