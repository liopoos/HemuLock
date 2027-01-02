//
//  AutoLockPanelView.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/1.
//

import SwiftUI

struct AutoLockPanelView: View {
    @Environment(AppStateContainer.self) private var state

    var body: some View {
        @Bindable var state = state
        let config = state.appConfig.autoLock
        let monitor = state.autoLock
        Form {
            Section {
                Toggle("AUTO_LOCK".localized, isOn: $state.isAutoLockEnabled)
                Picker("AUTO_LOCK_MODE".localized, selection: $state.appConfig.autoLock.mode) {
                    Text("AUTO_LOCK_ACTIVE".localized).tag(AutoLockConfig.Mode.active)
                    Text("AUTO_LOCK_PASSIVE".localized).tag(AutoLockConfig.Mode.passive)
                }
                .pickerStyle(.segmented)
                if let selected = config.device {
                    LabeledContent("AUTO_LOCK_DEVICE".localized) {
                        Text(verbatim: selected.title).lineLimit(1).truncationMode(.middle)
                        Button("AUTO_LOCK_CLEAR".localized) { state.appConfig.autoLock.device = nil }
                    }
                }
                HStack {
                    Text(monitor.status)
                        .foregroundStyle(monitor.lockFailed ? Color.red : Color.secondary)
                    Spacer()
                    if let connection = monitor.connectionStatus {
                        Text(connection).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                numberRow("AUTO_LOCK_THRESHOLD".localized, value: $state.appConfig.autoLock.threshold, format: .signal)
                numberRow("AUTO_LOCK_WEAK_DELAY".localized, value: $state.appConfig.autoLock.weakDelay, format: .seconds)
                numberRow("AUTO_LOCK_SIGNAL_TIMEOUT".localized, value: $state.appConfig.autoLock.signalTimeout,
                          format: .seconds)
            }

            Section("SELECT_DEVICE".localized) {
                if let message = monitor.scanMessage {
                    Text(message).foregroundStyle(.secondary)
                }
                ForEach(monitor.devices) { reading in
                    let selected = config.device?.id == reading.id
                    Button {
                        state.appConfig.autoLock.device = reading.device
                    } label: {
                        HStack {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            Text(verbatim: reading.device.title).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(verbatim: "\(reading.rssi) dBm").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .onAppear { monitor.isBrowsingSettings = true }
        .onDisappear { monitor.isBrowsingSettings = false }
    }

    private func numberRow(_ title: String, value: Binding<Int>, format: FieldFormat) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, formatter: format.formatter)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 50)
            Text(verbatim: format.unit).frame(width: 32, alignment: .leading)
            Stepper(title, value: value, in: format.range)
                .labelsHidden()
        }
    }

    private struct FieldFormat {
        static let signal = FieldFormat(unit: "dBm", range: AutoLockConfig.thresholds)
        static let seconds = FieldFormat(unit: "AUTO_LOCK_SECONDS".localized, range: AutoLockConfig.timingRange)

        let unit: String
        let range: ClosedRange<Int>
        let formatter = NumberFormatter()

        init(unit: String, range: ClosedRange<Int>) {
            self.unit = unit
            self.range = range
            formatter.allowsFloats = false
            formatter.minimum = NSNumber(value: range.lowerBound)
            formatter.maximum = NSNumber(value: range.upperBound)
        }
    }
}
