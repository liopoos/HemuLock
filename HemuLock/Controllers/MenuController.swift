//
//  MenuController.swift
//  HemuLock
//
//  Created by hades on 2024/1/19.
//

import AppKit
import Foundation
import Logging

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private static let deviceLimit = 12
    private let logger = LogManager.shared.logger(for: "MenuController")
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

        mainMenu.addItem(withTitle: "AUTO_LOCK".localized, action: #selector(toggleAutoLock),
                         keyEquivalent: "").tag = MenuItem.autoLock.tag
        let deviceMenu = NSMenu()
        deviceMenu.delegate = self
        deviceMenu.autoenablesItems = false
        deviceMenu.addItem(withTitle: "BLE_STARTING".localized, action: nil, keyEquivalent: "")
        let devices = mainMenu.addItem(withTitle: "SELECT_DEVICE".localized, action: nil, keyEquivalent: "")
        devices.tag = MenuItem.selectDevice.tag
        devices.submenu = deviceMenu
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

        featuresSubMenu.addItem(withTitle: "ACCESS_TITLE".localized, action: #selector(toggleAccess),
                                keyEquivalent: "").tag = MenuItem.access.tag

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

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === mainMenu.item(withTag: MenuItem.selectDevice.tag)?.submenu {
            updateDeviceMenu(menu)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === mainMenu.item(withTag: MenuItem.selectDevice.tag)?.submenu {
            appState.autoLock.onMenuRefresh = { [weak self, weak menu] in
                if let menu { self?.updateDeviceMenu(menu) }
            }
            return
        }
        appState.refreshLoginStatus()
        let autoLock = appState.appConfig.autoLock
        menu.item(withTag: MenuItem.autoLock.tag)?.state = autoLock.isEnabled ? .on : .off
        menu.item(withTag: MenuItem.selectDevice.tag)?.isEnabled = autoLock.isEnabled
        menu.item(withTag: MenuItem.setLaunchAtLogin.tag)?.state = switch appState.loginStatus {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
        menu.item(withTag: MenuItem.setEventRecord.tag)?.state = appState.appConfig.isRecordEvent ? .on : .off
        updateSubMenu(menu)
        updateRecordsMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        if menu !== mainMenu { appState.autoLock.onMenuRefresh = nil }
    }

    private func updateDeviceMenu(_ menu: NSMenu) {
        let monitor = appState.autoLock
        populateDeviceMenu(menu, devices: monitor.devices, selected: appState.appConfig.autoLock.device,
                           message: monitor.scanMessage)
    }

    func populateDeviceMenu(_ menu: NSMenu, devices: [AutoLockMonitor.Reading],
                            selected: BluetoothDevice?, message: String?) {
        var rows: [(title: String, device: BluetoothDevice?)] = []
        if let selected {
            let reading = devices.first { $0.id == selected.id }
            let signal = reading.map { "\($0.rssi) dBm" } ?? "BLE_NOT_SEEN".localized
            rows.append(("\(selected.title)   \(signal)", selected))
        }

        let candidates = devices.filter { $0.id != selected?.id }
        let slots = Self.deviceLimit - rows.count
        let hasMore = candidates.count > slots
        // Rank by signal for inclusion, but keep the scanner's stable row order.
        let visible = Set(candidates.sorted { $0.rssi > $1.rssi }.prefix(slots).map(\.id))
        for reading in candidates where visible.contains(reading.id) {
            rows.append(("\(reading.device.title)   \(reading.rssi) dBm", reading.device))
        }
        if let message { rows.append((message, nil)) }

        if let item = menu.highlightedItem, let device = item.representedObject as? BluetoothDevice {
            let index = menu.index(of: item)
            if !rows.indices.contains(index) || rows[index].device?.id != device.id { return }
        }
        if menu.numberOfItems != rows.count + (hasMore ? 2 : 0) {
            while menu.numberOfItems > rows.count { menu.removeItem(at: rows.count) }
            while menu.numberOfItems < rows.count { menu.addItem(NSMenuItem()) }
            if hasMore {
                menu.addItem(.separator())
                menu.addItem(withTitle: "VIEW_ALL_DEVICES".localized, action: #selector(viewAllDevices),
                             keyEquivalent: "").target = self
            }
        }
        for (item, row) in zip(menu.items, rows) {
            let (title, device) = row
            item.title = title
            item.isEnabled = device != nil
            item.target = self
            item.action = device == nil ? nil : #selector(selectDevice)
            item.representedObject = device
            item.state = device != nil && device?.id == selected?.id ? .on : .off
        }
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
            featuresMenu.item(withTag: MenuItem.access.tag)?.state = appState.isAccessEnabled ? .on : .off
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
        let result = lockScreenNow()
        guard result != 0 else { return }

        logger.error("Screen lock request failed, code=\(result)")
        let alert = NSAlert()
        alert.messageText = "LOCK_FAILED".localized
        NSApp.activate()
        alert.runModal()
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
    @objc private func toggleAccess() { appState.isAccessEnabled.toggle() }
    @objc private func toggleAutoLock() { appState.isAutoLockEnabled.toggle() }
    @objc private func viewAllDevices() { settings.present(selecting: "AUTO_LOCK") }
    @objc private func selectDevice(_ item: NSMenuItem) {
        guard let device = item.representedObject as? BluetoothDevice else { return }
        appState.appConfig.autoLock.device = device
    }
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
