//
//  AppDelegate.swift
//  HemuLock
//
//  Created by hades on 2021/3/31.
//

import AppKit
import Observation
import UserNotifications

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var menu = MenuController()
    private var statusItem: NSStatusItem?
    private var observer: EventObserver?
    private let amberDot = DoNotDisturbDot()
    private var statusTimer: Timer?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Keep the menu bar presentation without LSUIElement, which can restrict BLE discovery.
        NSApp.setActivationPolicy(.accessory)
        let current = NSRunningApplication.current
        let identifier = AppInfoHelper.shared.bundleIdentifier
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        // Simultaneous launches must agree on a winner, or both processes may quit.
        guard let existing = instances.first(where: {
            $0 != current && !$0.isTerminated &&
                ($0.isFinishedLaunching || $0.processIdentifier < current.processIdentifier)
        }) else { return }

        NSApp.yieldActivation(to: existing)
        existing.activate(from: current, options: [])
        NSApp.terminate(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.bindSettingsShortcut()
        UNUserNotificationCenter.current().delegate = SystemNotificationManager.shared

        setUpStatusItem()

        observer = EventObserver(dispatcher: .standard)
        NotificationCenter.default.post(name: Event.appBoot.notification, object: nil)
        Task {
            await appState.refreshHistory()
            await appState.refreshNotifications()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard statusItem != nil else { return }
        appState.refreshLoginStatus()
        Task { await appState.refreshNotifications() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard statusItem != nil else { return }
        statusTimer?.invalidate()
        KeepAwakeManager.shared.stop()
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = menu.mainMenu
        statusItem = item
        guard let button = item.button else { return }
        amberDot.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(amberDot)
        NSLayoutConstraint.activate([
            amberDot.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            amberDot.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            amberDot.widthAnchor.constraint(equalToConstant: 20),
            amberDot.heightAnchor.constraint(equalToConstant: 20)
        ])
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(refreshStatusIcon), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshStatusIcon),
                                                         name: NSWorkspace.didWakeNotification, object: nil)
        observeStatusIcon()
    }

    private func observeStatusIcon() {
        withObservationTracking {
            refreshStatusIcon()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeStatusIcon() }
        }
    }

    @objc private func refreshStatusIcon(_ notification: Notification? = nil) {
        guard let button = statusItem?.button else { return }
        statusTimer?.invalidate()
        let now = Date()
        let schedule = appState.appConfig.doNotDisturb
        let isQuiet = !schedule.mutedActions(at: now).isEmpty
        menu.updateStatusLight(isQuiet: isQuiet)
        let indicator: StatusIndicator
        if KeepAwakeManager.shared.isActive {
            indicator = .awake
        } else {
            indicator = isQuiet ? .quiet : .idle
        }
        amberDot.isHidden = indicator != .quiet
        button.image = statusIcon(indicator)
        button.setAccessibilityLabel(indicator.label)

        if let boundary = schedule.nextBoundary(after: now) {
            let timer = Timer(fire: boundary, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshStatusIcon() }
            }
            statusTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func statusIcon(_ indicator: StatusIndicator) -> NSImage? {
        guard let lock = NSImage(named: "MenuIcon") else { return nil }
        let size = NSSize(width: 20, height: 20)
        let icon = NSImage(size: size, flipped: false) { rect in
            lock.draw(in: rect)
            if indicator != .idle, let context = NSGraphicsContext.current?.cgContext {
                let dot = DoNotDisturbDot.rect
                // A transparent gap keeps the dot distinct under either menu bar tint.
                context.saveGState()
                context.setBlendMode(.clear)
                context.fillEllipse(in: dot.insetBy(dx: -1.5, dy: -1.5))
                if indicator == .awake {
                    context.setBlendMode(.normal)
                    context.setFillColor(NSColor.black.cgColor)
                    context.fillEllipse(in: dot)
                }
                context.restoreGState()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }
}

private enum StatusIndicator {
    case idle, awake, quiet

    var label: String {
        let name = AppInfoHelper.shared.appName
        switch self {
        case .idle: return name
        case .awake: return "\(name) · \("KEEP_AWAKE_ACTIVE".localized)"
        case .quiet: return "\(name) · \("DND_ACTIVE".localized)"
        }
    }
}

// AppKit tints the entire template image, so the amber dot needs its own drawing surface.
private final class DoNotDisturbDot: NSView {
    nonisolated static let rect = CGRect(x: 13, y: 1, width: 6, height: 6)

    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 1, green: 0.69, blue: 0, alpha: 1).setFill()
        NSBezierPath(ovalIn: Self.rect).fill()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
