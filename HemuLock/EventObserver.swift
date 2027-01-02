//
//  EventObserver.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import AppKit
import Foundation

@MainActor
final class EventObserver: NSObject {
    private let dispatcher: EventDispatcher

    init(dispatcher: EventDispatcher) {
        self.dispatcher = dispatcher
        super.init()

        for event in Event.allCases {
            let selector = #selector(handleEvent(_:))
            switch event {
            case .systemLock, .systemUnLock:
                DistributedNotificationCenter.default.addObserver(self, selector: selector, name: event.notification, object: nil)
            case .appBoot:
                NotificationCenter.default.addObserver(self, selector: selector, name: event.notification, object: nil)
            default:
                NSWorkspace.shared.notificationCenter.addObserver(self, selector: selector, name: event.notification, object: nil)
            }
        }
    }

    @objc private func handleEvent(_ notification: Notification) {
        guard let event = Event.allCases.first(where: { $0.notification == notification.name }) else { return }
        let context = EventContext(event: event, date: Date(), config: appState.appConfig)
        Task { await dispatcher.dispatch(context) }
    }
}
