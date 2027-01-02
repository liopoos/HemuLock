//
//  KeepAwakePanelView.swift
//  HemuLock
//
//  Created by Codex on 2026/10/1.
//

import SwiftUI

struct KeepAwakePanelView: View {
    @Environment(AppStateContainer.self) private var state
    @State private var isAddingDuration = false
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
            Section("KEEP_AWAKE_CUSTOM".localized) {
                let durations = state.appConfig.customKeepAwakeMinutes
                ForEach(durations, id: \.self) { minutes in
                    let title = KeepAwakeOption.custom(minutes: minutes).title
                    LabeledContent(title) {
                        Button(role: .destructive) {
                            state.appConfig.customKeepAwakeMinutes.removeAll { $0 == minutes }
                        } label: {
                            Label(String(format: "KEEP_AWAKE_REMOVE".localized, title), systemImage: "minus.circle")
                                .labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                }
                if durations.count < AppConfig.customAwakeLimit {
                    Button { isAddingDuration = true } label: {
                        Label("KEEP_AWAKE_ADD_DURATION".localized, systemImage: "plus")
                    }
                    .popover(isPresented: $isAddingDuration) { AddDurationPopover() }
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

private struct AddDurationPopover: View {
    @Environment(AppStateContainer.self) private var state
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var input = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("KEEP_AWAKE_ADD_TITLE".localized).font(.headline)
            HStack {
                TextField("KEEP_AWAKE_MINUTES_INPUT".localized, text: $input)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                Text("KEEP_AWAKE_MINUTES".localized)
            }
            if !input.isEmpty, let validationMessage {
                Text(validationMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("CANCEL".localized) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("KEEP_AWAKE_ADD".localized) {
                    guard let minutes else { return }
                    state.appConfig.customKeepAwakeMinutes.append(minutes)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(validationMessage != nil)
            }
        }
        .padding()
        .frame(width: 260)
        .onAppear { isFocused = true }
    }

    private var minutes: Int? {
        Int(input.trimmingCharacters(in: .whitespaces))
    }

    private var validationMessage: String? {
        guard let minutes, AppConfig.customAwakeMinutesRange.contains(minutes) else {
            return "KEEP_AWAKE_INVALID".localized
        }
        if state.appConfig.customKeepAwakeMinutes.contains(minutes) {
            return "KEEP_AWAKE_DUPLICATE".localized
        }
        return nil
    }
}
