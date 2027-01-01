//
//  EventDispatcher.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2026/12/31.
//

import Foundation
import Logging

/// Each action sees the event time and settings captured before dispatch.
struct EventContext: Sendable {
    let event: Event
    let date: Date
    let config: AppConfig
    let mutedActions: Set<MutedAction>

    init(event: Event, date: Date, config: AppConfig) {
        self.event = event
        self.date = date
        self.config = config
        mutedActions = config.doNotDisturb.mutedActions(at: date)
    }
}

struct EventAction: Sendable {
    enum Scope: Sendable {
        case selected
        // Includes events disabled in the global selection, e.g. history.
        case all
    }

    let name: String
    private let events: Set<Event>
    private let scope: Scope
    private let isEnabled: @Sendable (EventContext) -> Bool
    let run: @Sendable (EventContext) async throws -> Void

    init(_ name: String, events: Set<Event> = Set(Event.allCases), scope: Scope = .selected,
         when isEnabled: @escaping @Sendable (EventContext) -> Bool = { _ in true },
         run: @escaping @Sendable (EventContext) async throws -> Void) {
        self.name = name
        self.events = events
        self.scope = scope
        self.isEnabled = isEnabled
        self.run = run
    }

    func matches(_ context: EventContext) -> Bool {
        events.contains(context.event)
            && (scope == .all || context.config.activeEvents.contains(context.event.tag))
            && isEnabled(context)
    }
}

struct EventDispatcher: Sendable {
    let actions: [EventAction]
    private let logger = LogManager.shared.logger(for: "EventDispatcher")

    func dispatch(_ context: EventContext) async {
        logger.info("Event: \(context.event.name)")
        await withTaskGroup(of: Void.self) { group in
            for action in actions where action.matches(context) {
                group.addTask {
                    do {
                        try await action.run(context)
                        logger.info("\(action.name) completed for \(context.event.name)")
                    } catch {
                        // Network errors can contain a full URL with credentials.
                        logger.error("\(action.name) failed for \(context.event.name), code \((error as NSError).code)")
                    }
                }
            }
        }
    }
}
