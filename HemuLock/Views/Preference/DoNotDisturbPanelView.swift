//
//  DoNotDisturbPanelView.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/1.
//

import SwiftUI

struct DoNotDisturbPanelView: View {
    @Environment(AppStateContainer.self) private var state
    @State private var draft: DoNotDisturbRule?
    @State private var pendingDeletion: DoNotDisturbRule?

    var body: some View {
        @Bindable var state = state
        Form {
            Section {
                Toggle("SET_DO_NOT_DISTURB".localized, isOn: $state.appConfig.doNotDisturb.isEnabled)
                    .disabled(state.appConfig.doNotDisturb.rules.isEmpty)
            } footer: {
                Text("DND_DESCRIPTION".localized)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section("DND_RULES".localized) {
                if state.appConfig.doNotDisturb.rules.isEmpty {
                    Text("DND_EMPTY".localized).foregroundStyle(.secondary)
                }
                ForEach($state.appConfig.doNotDisturb.rules) { $rule in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.timeRange).font(.headline).monospacedDigit()
                            Text(rule.repeatSummary)
                            Text(rule.actionSummary).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("DND_EDIT".localized) { draft = rule }
                        Button(role: .destructive) { pendingDeletion = rule } label: {
                            Label("DND_DELETE".localized, systemImage: "trash").labelStyle(.iconOnly)
                        }
                        .help("DND_DELETE".localized)
                        Toggle(rule.repeatSummary + " " + rule.timeRange, isOn: $rule.isEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
                Button { draft = DoNotDisturbRule() } label: {
                    Label("DND_ADD".localized, systemImage: "plus")
                }
            }
        }
        .sheet(item: $draft) { rule in
            RuleEditor(rule: rule, editing: state.appConfig.doNotDisturb.rules.contains { $0.id == rule.id }) {
                state.appConfig.doNotDisturb.save($0)
            }
        }
        .confirmationDialog("DND_DELETE_CONFIRM".localized, isPresented: Binding(
            get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
        ), titleVisibility: .visible, presenting: pendingDeletion) { rule in
            Button("DND_DELETE".localized, role: .destructive) { state.appConfig.doNotDisturb.remove(rule) }
            Button("CANCEL".localized, role: .cancel) {}
        } message: { rule in
            Text(rule.repeatSummary + "  " + rule.timeRange)
        }
    }
}

private struct RuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var rule: DoNotDisturbRule
    let editing: Bool
    let save: (DoNotDisturbRule) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text((editing ? "DND_EDIT_TITLE" : "DND_ADD").localized)
                .font(.headline).padding(.top)
            Form {
                Section("DND_REPEAT".localized) {
                    HStack {
                        Button("DND_DAILY".localized) { rule.days = DoNotDisturbRule.everyDay }
                        Button("DND_WEEKDAYS".localized) { rule.days = DoNotDisturbRule.weekdays }
                        Button("DND_WEEKEND".localized) { rule.days = DoNotDisturbRule.weekend }
                    }
                    HStack {
                        ForEach(DoNotDisturbRule.dayOrder, id: \.self) { day in
                            Toggle(Calendar.current.shortStandaloneWeekdaySymbols[day - 1],
                                   isOn: membership(day, in: $rule.days))
                                .toggleStyle(.button)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                Section {
                    Toggle("DND_ALL_DAY".localized, isOn: $rule.allDay)
                    DatePicker("DND_START".localized, selection: time($rule.startMinute),
                               displayedComponents: .hourAndMinute)
                        .disabled(rule.allDay)
                    DatePicker((rule.isOvernight ? "DND_END_NEXT" : "DND_END").localized,
                               selection: time($rule.endMinute), displayedComponents: .hourAndMinute)
                        .disabled(rule.allDay)
                }
                Section("DND_ACTIONS".localized) {
                    HStack(spacing: 24) {
                        ForEach(MutedAction.allCases, id: \.self) { action in
                            Toggle(action.title, isOn: membership(action, in: $rule.actions))
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if !rule.isValid {
                    Text("DND_INVALID".localized).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("CANCEL".localized) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("DND_SAVE".localized) {
                    save(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!rule.isValid)
            }
            .padding()
        }
        .frame(width: 490, height: 475)
    }

    private func membership<T: Hashable>(_ value: T, in selection: Binding<Set<T>>) -> Binding<Bool> {
        Binding(get: { selection.wrappedValue.contains(value) }, set: { selected in
            if selected { selection.wrappedValue.insert(value) }
            else { selection.wrappedValue.remove(value) }
        })
    }

    // Use a fixed local day so a daylight-saving transition today doesn't skip a picker value.
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return Binding(
            get: { midnight.addingTimeInterval(Double(minutes.wrappedValue * 60)) },
            set: { minutes.wrappedValue = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) }
        )
    }
}

private extension DoNotDisturbRule {
    static let dayOrder = [2, 3, 4, 5, 6, 7, 1]

    var isOvernight: Bool { !allDay && startMinute > endMinute }

    var timeRange: String {
        if allDay { return "DND_ALL_DAY".localized }
        let start = String(format: "%02d:%02d", startMinute / 60, startMinute % 60)
        let end = String(format: "%02d:%02d", endMinute / 60, endMinute % 60)
        return start + " – " + (isOvernight ? "DND_NEXT_DAY".localized + " " : "") + end
    }

    var repeatSummary: String {
        if days == Self.everyDay { return "DND_DAILY".localized }
        if days == Self.weekdays { return "DND_WEEKDAYS".localized }
        if days == Self.weekend { return "DND_WEEKEND".localized }
        let names = Calendar.current.shortStandaloneWeekdaySymbols
        return Self.dayOrder.filter(days.contains).map { names[$0 - 1] }.joined(separator: " · ")
    }

    var actionSummary: String {
        MutedAction.allCases.filter(actions.contains).map(\.title).joined(separator: " · ")
    }
}

private extension MutedAction {
    var title: String {
        switch self {
        case .notification: "DND_NOTIFICATION".localized
        case .script: "DND_SCRIPT".localized
        }
    }
}
