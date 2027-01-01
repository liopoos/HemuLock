//
//  DoNotDisturbConfig.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/1.
//

import Foundation

enum MutedAction: String, Codable, CaseIterable, Sendable {
    case notification, script

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "notification", "webhook": self = .notification
        case "script": self = .script
        default: throw CocoaError(.coderReadCorrupt)
        }
    }
}

struct DoNotDisturbRule: Identifiable, Codable, Equatable, Sendable {
    static let weekdays = Set(2...6)
    static let weekend: Set<Int> = [7, 1]
    static let everyDay = Set(1...7)

    let id: UUID
    var isEnabled = true
    var days = everyDay
    var startMinute = 22 * 60
    var endMinute = 7 * 60
    var allDay = false
    var actions = Set(MutedAction.allCases)

    init() {
        id = UUID()
    }

    var isValid: Bool {
        !days.isEmpty && days.isSubset(of: Self.everyDay) && !actions.isEmpty &&
            (0..<1440).contains(startMinute) && (0..<1440).contains(endMinute) &&
            (allDay || startMinute != endMinute)
    }

    func matches(weekday: Int, minute: Int) -> Bool {
        guard isEnabled else { return false }
        if allDay { return days.contains(weekday) }
        if startMinute < endMinute {
            return days.contains(weekday) && startMinute <= minute && minute < endMinute
        }
        // After midnight, an overnight rule still belongs to its starting weekday.
        let yesterday = weekday == 1 ? 7 : weekday - 1
        return (minute >= startMinute && days.contains(weekday)) ||
            (minute < endMinute && days.contains(yesterday))
    }
}

struct DoNotDisturbConfig: Codable, Equatable, Sendable {
    var isEnabled = false
    var rules: [DoNotDisturbRule] = []

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        rules = try values.decode([DoNotDisturbRule].self, forKey: .rules)
        guard rules.allSatisfy(\.isValid), Set(rules.map(\.id)).count == rules.count else {
            throw CocoaError(.coderReadCorrupt)
        }
    }

    mutating func save(_ rule: DoNotDisturbRule) {
        if let index = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[index] = rule
        } else {
            if rules.isEmpty { isEnabled = true }
            rules.append(rule)
        }
    }

    mutating func remove(_ rule: DoNotDisturbRule) {
        rules.removeAll { $0.id == rule.id }
        if rules.isEmpty { isEnabled = false }
    }

    func mutedActions(at date: Date, calendar: Calendar = .current) -> Set<MutedAction> {
        guard isEnabled else { return [] }
        let weekday = calendar.component(.weekday, from: date)
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        var result: Set<MutedAction> = []
        for rule in rules where rule.matches(weekday: weekday, minute: minute) {
            result.formUnion(rule.actions)
        }
        return result
    }

    func nextBoundary(after date: Date, calendar: Calendar = .current) -> Date? {
        guard isEnabled else { return nil }
        let enabled = rules.filter(\.isEnabled)
        guard !enabled.isEmpty else { return nil }
        // Midnight also changes the selected weekday for all-day and overnight rules.
        var next = calendar.dateInterval(of: .day, for: date)?.end
        for rule in enabled where !rule.allDay {
            for minute in [rule.startMinute, rule.endMinute] {
                let time = DateComponents(hour: minute / 60, minute: minute % 60, second: 0)
                if let boundary = calendar.nextDate(after: date, matching: time, matchingPolicy: .nextTime),
                   boundary < (next ?? .distantFuture) {
                    next = boundary
                }
            }
        }
        return next
    }
}
