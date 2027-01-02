//
//  EventPanelView.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/2.
//

import SwiftUI

struct EventPanelView: View {
    @Environment(AppStateContainer.self) private var state
    @State private var counts = RecordStatistics()
    @State private var confirmClear = false

    var body: some View {
        @Bindable var state = state
        Form {
            Toggle("EVENT_ENABLE_RECORDING".localized, isOn: $state.appConfig.isRecordEvent)
            Section("EVENT_STATISTICS".localized) {
                LabeledContent("EVENT_STATISTICS_TODAY".localized, value: counts.today.formatted())
                LabeledContent("EVENT_STATISTICS_LAST3DAYS".localized, value: counts.lastThreeDays.formatted())
                LabeledContent("EVENT_STATISTICS_TOTAL".localized, value: counts.total.formatted())
                Button("EVENT_CLEAR_ALL".localized, role: .destructive) { confirmClear = true }
            }
            Section("EVENT_SELECT_TYPES".localized) {
                EventToggles(selection: $state.appConfig.activeEvents)
                HStack {
                    Button("EVENT_SELECT_ALL".localized) { state.appConfig.activeEvents = Event.allCases.map(\.tag) }
                    Button("EVENT_DESELECT_ALL".localized) { state.appConfig.activeEvents = [] }
                }
            }
        }
        .task(id: state.historyRevision) {
            do { counts = try await RecordRepository.shared.statistics() }
            catch { state.historyError = "HISTORY_ERROR".localized }
        }
        .alert("EVENT_CLEAR_CONFIRM_TITLE".localized, isPresented: $confirmClear) {
            Button("EVENT_CLEAR_CONFIRM_YES".localized, role: .destructive) {
                Task {
                    do {
                        try await RecordRepository.shared.clear()
                        await state.refreshHistory()
                    } catch {
                        state.historyError = "HISTORY_ERROR".localized
                    }
                }
            }
            Button("EVENT_CLEAR_CONFIRM_NO".localized, role: .cancel) {}
        } message: {
            Text("EVENT_CLEAR_CONFIRM_MESSAGE".localized)
        }
    }
}

struct EventToggles: View {
    @Binding var selection: [Int]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                            GridItem(.flexible(), alignment: .leading)], spacing: 12) {
            ForEach(Event.allCases, id: \.tag) { event in
                Toggle("EVENT_\(event.name)".localized, isOn: Binding(
                    get: { selection.contains(event.tag) },
                    set: { enabled in
                        if enabled { selection.append(event.tag) }
                        else { selection.removeAll { $0 == event.tag } }
                    }
                ))
            }
        }
        .toggleStyle(.checkbox)
        .padding(.vertical, 6)
    }
}
