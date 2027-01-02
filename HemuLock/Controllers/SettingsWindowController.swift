//
//  SettingsWindowController.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2026/12/31.
//

import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    private let tabs = NSTabViewController()

    init() {
        tabs.tabStyle = .toolbar
        tabs.tabViewItems = [
            Self.tab("GENERA_TITLE", symbol: "gearshape", content: GeneraPanelView()),
            Self.tab("AUTO_LOCK", symbol: "lock", content: AutoLockPanelView()),
            Self.tab("KEEP_AWAKE_TAB", symbol: "sun.max", content: KeepAwakePanelView()),
            Self.tab("EVENT_PANEL_TITLE", symbol: "calendar.badge.clock", content: EventPanelView()),
            Self.tab("NOTIFY_TITLE", symbol: "bell", content: NotifyPanelView()),
            Self.tab("ACCESS_TITLE", symbol: "network", content: AccessPanelView()),
            Self.tab("DO_NOT_DISTURB_TITLE", symbol: "moon", content: DoNotDisturbPanelView()),
            Self.tab("HISTORY_TITLE", symbol: "clock", content: HistoryPanelView())
        ]

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.toolbar?.displayMode = .iconAndLabel
        window.setContentSize(NSSize(width: 640, height: 560))
        window.level = .floating
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func present(selecting identifier: String? = nil) {
        appState.refreshLoginStatus()
        if let identifier, let index = tabs.tabViewItems.firstIndex(where: { $0.identifier as? String == identifier }) {
            tabs.selectedTabViewItemIndex = index
        }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private static func tab(_ key: String, symbol: String, content: some View) -> NSTabViewItem {
        let title = key.localized
        let panel = SettingsPanel(content: content).environment(appState)
        let host = NSHostingController(rootView: panel)
        host.title = title
        let item = NSTabViewItem(viewController: host)
        item.identifier = key
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }
}

private struct SettingsPanel<Content: View>: View {
    @Environment(AppStateContainer.self) private var state
    let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content.formStyle(.grouped)
            if let error = state.settingsError ?? state.historyError {
                Text(error).foregroundStyle(.red).padding()
            }
            if let feedback = state.feedback {
                HStack {
                    Text(feedback)
                    Button("DISMISS".localized) { state.feedback = nil }
                }
                .padding()
            }
        }
    }
}
