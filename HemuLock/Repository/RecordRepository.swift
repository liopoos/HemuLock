//
//  RecordRepository.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import Foundation
import SQLite

struct RecordStatistics {
    var today = 0
    var lastThreeDays = 0
    var total = 0
}

actor RecordRepository {
    static let shared = RecordRepository()

    private let id = SQLite.Expression<Int>("id")
    private let event = SQLite.Expression<String>("event")
    private let isNotify = SQLite.Expression<Bool>("is_notify")
    private let time = SQLite.Expression<Date>("time")
    private let table = Table("record")
    private var storage: SQLiteManager?

    func databaseDirectory() throws -> URL { try open().directory }

    func usingLegacyDatabase() throws -> Bool { try open().usingLegacyDatabase }

    private func open() throws -> SQLiteManager {
        if let storage { return storage }
        let manager = try SQLiteManager()
        try manager.database.run(table.create(ifNotExists: true) { builder in
            builder.column(id, primaryKey: .autoincrement)
            builder.column(event)
            builder.column(isNotify)
            builder.column(time)
        })
        storage = manager
        return manager
    }

    func insert(_ value: Event, at timestamp: Date) throws {
        // The legacy schema requires this column. It is not a delivery receipt.
        try open().database.run(table.insert(event <- value.rawValue, isNotify <- false, time <- timestamp))
    }

    func recent() throws -> [Record] {
        try records(table.order(time.desc, id.desc).limit(12))
    }

    func records(on date: Date) throws -> [Record] {
        let day = Calendar.current.dateInterval(of: .day, for: date)!
        return try records(table.filter(time >= day.start && time < day.end).order(time.desc, id.desc))
    }

    private func records(_ query: Table) throws -> [Record] {
        try open().database.prepare(query).map { row in
            Record(id: try row.get(id), event: try row.get(event),
                   isNotify: try row.get(isNotify), time: try row.get(time))
        }
    }

    func statistics(now: Date = Date()) throws -> RecordStatistics {
        let db = try open().database
        let calendar = Calendar.current
        let day = calendar.dateInterval(of: .day, for: now)!
        let start = calendar.date(byAdding: .day, value: -2, to: day.start)!
        return try RecordStatistics(
            today: db.scalar(table.filter(time >= day.start && time < day.end).count),
            lastThreeDays: db.scalar(table.filter(time >= start && time < day.end).count),
            total: db.scalar(table.count)
        )
    }

    func clear() throws {
        try open().database.run(table.delete())
    }
}
