//
//  HistoryPanelView.swift
//  HemuLock
//
//  Created by hades on 2025/12/20.
//

import SwiftUI

struct HistoryPanelView: View {
    @Environment(AppStateContainer.self) private var state
    @State private var daysAgo = 0
    @State private var records: [Record] = []
    @State private var loading = true

    var body: some View {
        VStack {
            Picker("HISTORY_DATE".localized, selection: $daysAgo) {
                Text("HISTORY_TODAY".localized).tag(0)
                Text("HISTORY_YESTERDAY".localized).tag(1)
                Text("HISTORY_DAY_BEFORE_YESTERDAY".localized).tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Table(records) {
                TableColumn("HISTORY_DATE".localized) { Text($0.time, style: .date) }
                TableColumn("HISTORY_TIME".localized) { Text($0.time.formatted(date: .omitted, time: .standard)) }
                TableColumn("HISTORY_EVENT".localized) { Text($0.event.localized) }
            }
            .alternatingRowBackgrounds(records.isEmpty ? .disabled : .enabled)
            .overlay {
                if loading { ProgressView() }
                else if records.isEmpty { Text("NO_EVENT_RECORD".localized).foregroundStyle(.secondary) }
            }
        }
        .padding(20)
        .task(id: [daysAgo, state.historyRevision]) {
            loading = true
            defer { loading = false }
            do {
                let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
                let rows = try await RecordRepository.shared.records(on: date)
                if !Task.isCancelled { records = rows }
            } catch {
                state.historyError = "HISTORY_ERROR".localized
            }
        }
    }
}
