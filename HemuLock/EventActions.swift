//
//  EventActions.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2026/12/31.
//

import Foundation

extension EventDispatcher {
    static let standard = EventDispatcher(actions: [
        EventAction("lockTime", events: [.systemLock, .systemUnLock], scope: .all) { context in
            await appState.accessServer.recordLockTime(context.event == .systemLock ? context.date : nil)
        },
        EventAction("autoLock", events: [.systemLock, .systemUnLock, .systemSleep, .systemWake],
                    scope: .all) { context in
            await appState.autoLock.handle(context.event)
        },
        // History records even events that are disabled for outbound actions.
        EventAction("history", scope: .all, when: { $0.config.isRecordEvent }) { context in
            do {
                try await RecordRepository.shared.insert(context.event, at: context.date)
                await appState.refreshHistory()
            } catch {
                await MainActor.run { appState.historyError = "HISTORY_ERROR".localized }
                throw error
            }
        },
        EventAction("notification", when: {
            $0.config.isNotifyForEvents && $0.config.notifyType != Notify.none.tag &&
                !$0.mutedActions.contains(.notification)
        }) { context in
            do {
                try await NotifyManager.shared.send(.event(context.event, context.date), config: context.config)
            } catch {
                await SystemNotificationManager.shared.reportFailure(error)
                throw error
            }
        },
        EventAction("script", when: { $0.config.isExecScript && !$0.mutedActions.contains(.script) }) { context in
            try await ScriptManager.shared.run(context.event)
        }
    ])
}
