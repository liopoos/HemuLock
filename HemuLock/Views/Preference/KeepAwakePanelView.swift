//
//  KeepAwakePanelView.swift
//  HemuLock
//
//  Created by Codex on 2026/10/1.
//

import SwiftUI

struct KeepAwakePanelView: View {
    @Environment(AppStateContainer.self) private var state
    private let manager = KeepAwakeManager.shared

    var body: some View {
        @Bindable var state = state
        Form {
            Toggle("KEEP_AWAKE_ENABLE".localized, isOn: $state.appConfig.isKeepAwakeEnabled)
            Section("KEEP_AWAKE_PRESETS".localized) {
                ForEach(KeepAwakeOption.builtIns) { option in
                    Toggle(option.title, isOn: Binding(
                        get: { state.appConfig.enabledKeepAwakeOptions[option.id] ?? true },
                        set: { state.appConfig.enabledKeepAwakeOptions[option.id] = $0 }
                    ))
                }
            }
            Section("KEEP_AWAKE_PROCESS".localized) {
                if let pid = manager.currentPID {
                    Text(String(format: "KEEP_AWAKE_PROCESS_ID".localized, pid))
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(String(format: "KEEP_AWAKE_REMAINING".localized, manager.countdownText))
                            .monospacedDigit()
                    }
                    if let end = manager.endDate { Text(manager.untilTitle(for: end)) }
                    Button("KEEP_AWAKE_CANCEL".localized) { manager.stop() }
                } else {
                    Text("KEEP_AWAKE_INACTIVE".localized).foregroundStyle(.secondary)
                }
            }
        }
    }
}
