//
//  MenuController.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import AppKit
import Foundation

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    let mainMenu = NSMenu()
    private lazy var settings = SettingsWindowController()

    override init() {
        super.init()
        createMenu()
        bindActions(in: mainMenu)
    }

    private func createMenu() {
        mainMenu.delegate = self
        mainMenu.autoenablesItems = false

        let title = AppInfoHelper.shared.fullVersionString

        let appInfo = mainMenu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        appInfo.tag = MenuItem.appInfo.tag
        appInfo.isEnabled = false
        mainMenu.addItem(NSMenuItem.separator())

        mainMenu.addItem(withTitle: "LOCK_NOW".localized, action: #selector(MenuController.lockNow), keyEquivalent: "L")
        mainMenu.addItem(NSMenuItem.separator())

        mainMenu.addItem(withTitle: "RUN_SCREENSAVER".localized, action: #selector(MenuController.runScreenSaver), keyEquivalent: "S")
        mainMenu.addItem(NSMenuItem.separator())

        // Keep Awake sub menu
        let keepAwakeSubMenu = NSMenu()
        keepAwakeSubMenu.autoenablesItems = false
        let keepAwakeItem = mainMenu.addItem(withTitle: "KEEP_AWAKE".localized, action: nil, keyEquivalent: "")
        keepAwakeItem.tag = MenuItem.keepAwake.tag
        keepAwakeItem.submenu = keepAwakeSubMenu
        mainMenu.addItem(NSMenuItem.separator())

        // Event sub menu.
        let eventSubMenu = NSMenu()
        for event in Event.allCases {
            eventSubMenu.addItem(withTitle: "EVENT_\(event.name)".localized, action: #selector(MenuController.setEvent), keyEquivalent: "").tag = event.tag
            if [Event.screenWake.tag, Event.systemWake.tag, Event.systemShutdown.tag].contains(event.tag) {
                eventSubMenu.addItem(NSMenuItem.separator())
            }
        }
        let eventItem = mainMenu.addItem(withTitle: "SET_EVENT".localized, action: nil, keyEquivalent: "")
        eventItem.tag = MenuItem.event.tag
        eventItem.submenu = eventSubMenu

        mainMenu.addItem(withTitle: "RECORD_EVENT".localized, action: #selector(MenuController.recordEvent), keyEquivalent: "").tag = MenuItem.setEventRecord.tag
        mainMenu.addItem(NSMenuItem.separator())

        // Notify sub menu
        let notifySubMenu = NSMenu()
        for notify in Notify.allCases {
            notifySubMenu.addItem(withTitle: notify.name, action: #selector(MenuController.setNotify), keyEquivalent: "").tag = notify.tag
            if notify.tag == Notify.none.tag {
                notifySubMenu.addItem(NSMenuItem.separator())
            }
        }
        let notifyItem = mainMenu.addItem(withTitle: "SET_NOTIFY".localized, action: nil, keyEquivalent: "")
        notifyItem.tag = MenuItem.notify.tag
        notifyItem.submenu = notifySubMenu

        let notifyTestItem = mainMenu.addItem(withTitle: "NOTIFY_TEST".localized, action: #selector(MenuController.sendNotifyTest), keyEquivalent: "")
        notifyTestItem.tag = MenuItem.notifyTest.tag
        mainMenu.addItem(NSMenuItem.separator())

        // Features sub menu
        let featuresSubMenu = NSMenu()

        var subItem = featuresSubMenu.addItem(withTitle: "SET_SCRIPT".localized, action: #selector(MenuController.setScript), keyEquivalent: "")
        subItem.tag = MenuItem.setScript.tag

        subItem = featuresSubMenu.addItem(withTitle: "SET_DO_NOT_DISTURB".localized,
                                          action: #selector(toggleDoNotDisturb), keyEquivalent: "")
        subItem.tag = MenuItem.setDoNotDisturb.tag

        let featuresItem = mainMenu.addItem(withTitle: "FEATURES".localized, action: nil, keyEquivalent: "")
        featuresItem.tag = MenuItem.features.tag
        featuresItem.submenu = featuresSubMenu
        mainMenu.addItem(NSMenuItem.separator())

        let item = mainMenu.addItem(withTitle: "LAUNCH_AT_LOGIN".localized, action: #selector(MenuController.setLaunchLogin), keyEquivalent: "")
        item.tag = MenuItem.setLaunchAtLogin.tag

        mainMenu.addItem(withTitle: "SET_PREFERENCES".localized, action: #selector(MenuController.openPreferences), keyEquivalent: ",")

        mainMenu.addItem(NSMenuItem.separator())
        mainMenu.addItem(withTitle: "QUIT".localized, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    func bindSettingsShortcut() {
        let preferences = NSApp.mainMenu?.items.first?.submenu?.items.first { $0.keyEquivalent == "," }
        preferences?.target = self
        preferences?.action = #selector(openPreferences)
    }

    private func bindActions(in menu: NSMenu) {
        for item in menu.items {
            if let submenu = item.submenu { bindActions(in: submenu) }
            if let action = item.action, responds(to: action) { item.target = self }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        appState.refreshLoginStatus()
        menu.item(withTag: MenuItem.setLaunchAtLogin.tag)?.state = switch appState.loginStatus {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
        menu.item(withTag: MenuItem.setEventRecord.tag)?.state = appState.appConfig.isRecordEvent ? .on : .off
        updateSubMenu(menu)
        updateRecordsMenu()
    }

    func updateStatusLight(isQuiet: Bool) {
        let light = NSImage(named: isQuiet ? "AppStatus_Disturb" : "AppStatus_Run")
        light?.size = NSSize(width: 12, height: 12)
        mainMenu.item(withTag: MenuItem.appInfo.tag)?.image = light
    }

    private func updateSubMenu(_ menu: NSMenu) {
        if let eventItem = menu.item(withTag: MenuItem.event.tag) {
            let eventList = appState.appConfig.activeEvents
            for item in eventItem.submenu?.items ?? [] {
                item.state = eventList.contains(item.tag) ? .on : .off
            }
        }

        if let notifyItem = menu.item(withTag: MenuItem.notify.tag) {
            for item in notifyItem.submenu?.items ?? [] where !item.isSeparatorItem {
                item.state = item.tag == appState.appConfig.notifyType ? .on : .off
            }
        }

        if let notifyTestItem = menu.item(withTag: MenuItem.notifyTest.tag) {
            notifyTestItem.isHidden = appState.appConfig.notifyType == Notify.none.tag
        }

        if let keepAwakeItem = menu.item(withTag: MenuItem.keepAwake.tag), let subMenu = keepAwakeItem.submenu {
            keepAwakeItem.isEnabled = appState.appConfig.isKeepAwakeEnabled
            updateKeepAwakeMenu(subMenu)
        }

        if let featuresItem = menu.item(withTag: MenuItem.features.tag), let featuresMenu = featuresItem.submenu {
            if let item = featuresMenu.item(withTag: MenuItem.setDoNotDisturb.tag) {
                item.isHidden = appState.appConfig.doNotDisturb.rules.isEmpty
                item.state = appState.appConfig.doNotDisturb.isEnabled ? .on : .off
            }
            if let scriptItem = featuresMenu.item(withTag: MenuItem.setScript.tag) {
                scriptItem.state = appState.appConfig.isExecScript ? .on : .off
            }
        }
    }

    private func updateKeepAwakeMenu(_ menu: NSMenu) {
        let config = appState.appConfig
        let manager = KeepAwakeManager.shared
        menu.removeAllItems()
        let groups: [[KeepAwakeOption]] = [
            [.duration(.permanent)],
            KeepAwakeDuration.allCases.filter { $0 != .permanent }.map(KeepAwakeOption.duration),
            config.customKeepAwakeMinutes.map(KeepAwakeOption.custom),
            KeepAwakePreset.allCases.map(KeepAwakeOption.preset)
        ]
        for group in groups {
            let visible = group.filter { config.enabledKeepAwakeOptions[$0.id] ?? true }
            guard !visible.isEmpty else { continue }
            if menu.numberOfItems > 0 { menu.addItem(.separator()) }
            for option in visible {
                let item = menu.addItem(withTitle: option.title, action: #selector(setKeepAwake), keyEquivalent: "")
                item.tag = option.id
                item.representedObject = option
                item.target = self
                item.state = manager.activeOption == option ? .on : .off
                item.isEnabled = config.isKeepAwakeEnabled && (option.deadline ?? .distantFuture) > Date()
            }
        }

        guard let pid = manager.currentPID else { return }
        if menu.numberOfItems > 0 { menu.addItem(.separator()) }
        let cancel = menu.addItem(withTitle: "KEEP_AWAKE_CANCEL".localized, action: #selector(cancelKeepAwake), keyEquivalent: "")
        cancel.tag = MenuItem.cancelKeepAwake.tag
        cancel.target = self
        menu.addItem(.separator())
        let status = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        status.tag = MenuItem.keepAwakeStatus.tag
        status.isEnabled = false
        status.attributedTitle = NSAttributedString(
            string: "PID: \(pid)  ·  \(manager.countdownText)",
            attributes: [.foregroundColor: NSColor.secondaryLabelColor]
        )
    }

    private func updateRecordsMenu() {
        if let old = mainMenu.item(withTag: MenuItem.eventRecord.tag) { mainMenu.removeItem(old) }
        guard !appState.recentRecords.isEmpty else { return }
        let history = NSMenu()
        for record in appState.recentRecords {
            if history.numberOfItems > 0 {
                history.addItem(.separator())
            }
            let title = "EVENT_\(record.event)".localized
            let item = history.addItem(withTitle: title, action: nil, keyEquivalent: "")
            let label = NSMutableAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12)])
            label.append(NSAttributedString(string: "\n" + record.time.formatted(date: .numeric, time: .standard), attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor
            ]))
            item.attributedTitle = label
        }
        let index = mainMenu.indexOfItem(withTag: MenuItem.event.tag)
        let item = mainMenu.insertItem(withTitle: "EVENT_RECORDS".localized, action: nil, keyEquivalent: "", at: index)
        item.tag = MenuItem.eventRecord.tag
        item.submenu = history
    }

    // MARK: - Menu actions

    @objc func lockNow() {
        // The existing Lock Now command requests system sleep.
        sleepNow()
    }

    @objc func runScreenSaver() {
        let appPath = "/System/Library/CoreServices/ScreenSaverEngine.app"
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: appPath),
                                          configuration: NSWorkspace.OpenConfiguration(),
                                          completionHandler: nil)
    }

    @objc func setKeepAwake(_ menuItem: NSMenuItem) {
        guard let option = menuItem.representedObject as? KeepAwakeOption else { return }
        let manager = KeepAwakeManager.shared
        if manager.activeOption == option {
            manager.stop()
        } else {
            manager.start(option)
        }
    }

    @objc func cancelKeepAwake(_ menuItem: NSMenuItem) {
        KeepAwakeManager.shared.stop()
    }

    @objc private func sendNotifyTest() {
        Task {
            let alert = NSAlert()
            alert.messageText = await appState.testNotification()
            NSApp.activate()
            alert.runModal()
        }
    }

    @objc private func setScript() { appState.appConfig.isExecScript.toggle() }
    @objc private func toggleDoNotDisturb() { appState.appConfig.doNotDisturb.isEnabled.toggle() }
    @objc private func setNotify(_ item: NSMenuItem) { appState.appConfig.notifyType = item.tag }
    @objc private func setEvent(_ item: NSMenuItem) { appState.appConfig.toggleEvent(item.tag) }
    @objc private func recordEvent() { appState.appConfig.isRecordEvent.toggle() }

    @objc private func setLaunchLogin() {
        appState.setLaunchAtLogin(appState.loginStatus != .enabled)
        if appState.loginStatus == .requiresApproval || appState.feedback != nil { openPreferences() }
    }

    @objc func openPreferences() { settings.present() }
}
