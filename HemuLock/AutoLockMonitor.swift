//
//  AutoLockMonitor.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/1.
//

import CoreBluetooth
import Foundation
import Logging
import Observation

@MainActor @Observable
final class AutoLockMonitor: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    struct Reading: Identifiable {
        let device: BluetoothDevice
        let rssi: Int
        let seen: ContinuousClock.Instant
        var id: UUID { device.id }
    }

    private static let connectionTimeout = Duration.seconds(10)
    private static let retryDelay = Duration.seconds(30)
    private let logger = LogManager.shared.logger(for: "AutoLockMonitor")
    private var config = AutoLockConfig()
    private var central: CBCentralManager?
    private var timer: Timer?
    private var peripheral: CBPeripheral?
    private var pollTimer: Timer?
    private var connectionDeadline: ContinuousClock.Instant?
    private var retryAfter: ContinuousClock.Instant?
    private var isLocked = false
    private var isAsleep = false
    private var proximity = Proximity()
    @ObservationIgnored private var readings: [UUID: Reading] = [:]

    private(set) var devices: [Reading] = []
    private var bluetoothState = CBManagerState.unknown
    private(set) var lockFailed = false
    var isBrowsingSettings = false { didSet { updateScanning() } }
    var onMenuRefresh: (() -> Void)? { didSet { updateScanning() } }

    private var isBrowsing: Bool { isBrowsingSettings || onMenuRefresh != nil }
    private var target: UUID? { config.device?.id }

    var connectionStatus: String? {
        if retryAfter != nil { return "BLE_FALLBACK".localized }
        guard peripheral != nil else { return nil }
        return pollTimer == nil ? "BLE_CONNECTING".localized : "BLE_CONNECTED".localized
    }

    var scanMessage: String? {
        guard config.isEnabled else { return "BLE_ENABLE".localized }
        if central == nil {
            switch CBCentralManager.authorization {
            case .notDetermined: return "BLE_REENABLE".localized
            case .denied, .restricted: return "BLE_DENIED".localized
            default: break
            }
        }
        switch bluetoothState {
        case .unauthorized: return "BLE_DENIED".localized
        case .poweredOff: return "BLE_OFF".localized
        case .unsupported: return "BLE_UNSUPPORTED".localized
        case .poweredOn: return devices.isEmpty ? "BLE_SCANNING".localized : nil
        default: return "BLE_STARTING".localized
        }
    }

    var status: String {
        if lockFailed { return "LOCK_FAILED".localized }
        guard config.isEnabled else { return "AUTO_LOCK_OFF".localized }
        guard config.device != nil else { return "AUTO_LOCK_CHOOSE".localized }
        switch proximity.state {
        case .waiting: return "AUTO_LOCK_WAITING".localized
        case .nearby: return "AUTO_LOCK_NEARBY".localized
        case .weak: return "AUTO_LOCK_WEAK".localized
        }
    }

    func configure(_ config: AutoLockConfig) {
        if self.config.mode != config.mode || target != config.device?.id {
            disconnect()
        }
        if self.config.isEnabled != config.isEnabled || self.config.device != config.device ||
            self.config.threshold != config.threshold {
            proximity = Proximity()
            lockFailed = false
        }
        self.config = config
        logger.info("""
            Enabled=\(config.isEnabled), mode=\(config.mode.rawValue), device=\(config.device?.shortID ?? "none"), \
            threshold=\(config.threshold) dBm, \
            weakDelay=\(config.weakDelay)s, signalTimeout=\(config.signalTimeout)s
            """)
        updateScanning()
        if let peripheral, let pollTimer, pollTimer.timeInterval != pollInterval {
            startPolling(peripheral)
        }
    }

    func handle(_ event: Event) {
        switch event {
        case .systemLock:
            isLocked = true
            lockFailed = false
        case .systemUnLock: isLocked = false
        case .systemSleep: isAsleep = true
        case .systemWake: isAsleep = false
        default: return
        }
        updateScanning()
    }

    // Creating the central manager can prompt, even before a scan starts.
    func prepareBluetooth() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    private func updateScanning() {
        guard config.isEnabled, !isLocked, !isAsleep, isBrowsing || target != nil,
              CBCentralManager.authorization == .allowedAlways else {
            stopScanning()
            return
        }
        if !isBrowsing {
            readings.removeAll()
            devices.removeAll()
        }
        guard let central else {
            prepareBluetooth()
            return
        }
        guard central.state == .poweredOn else { return }
        let shouldScan = isBrowsing || pollTimer == nil
        if shouldScan && !central.isScanning {
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else if !shouldScan && central.isScanning {
            central.stopScan()
        }
        guard timer == nil else { return }
        let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer = tick
        RunLoop.main.add(tick, forMode: .common)
        logger.info("BLE monitoring started")
    }

    private func stopScanning() {
        guard let timer else { return }
        disconnect()
        timer.invalidate()
        self.timer = nil
        if central?.state == .poweredOn { central?.stopScan() }
        readings.removeAll()
        devices.removeAll()
        proximity = Proximity()
        logger.info("BLE monitoring stopped")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        let state = bluetoothState == .poweredOn ? "powered on" : scanMessage ?? "unknown"
        logger.info("Bluetooth: \(state), authorization=\(CBCentralManager.authorization.rawValue)")
        if bluetoothState == .poweredOn {
            updateScanning()
        } else {
            stopScanning()
        }
        onMenuRefresh?()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let rssi = RSSI.intValue
        guard timer != nil, isBrowsing || id == target, (-127 ... -1).contains(rssi) else { return }
        // Browsing can keep the scanner running alongside active RSSI reads.
        if id == target && pollTimer != nil { return }
        let now = ContinuousClock.now
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        recordSignal(id: id, name: name, rssi: rssi, at: now)
        guard id == target, config.mode == .active, self.peripheral == nil else { return }
        if let retryAfter, now < retryAfter { return }
        if advertisementData[CBAdvertisementDataIsConnectable] as? Bool == false {
            retryAfter = now + Self.retryDelay
            return
        }
        retryAfter = nil
        self.peripheral = peripheral
        connectionDeadline = now + Self.connectionTimeout
        central.connect(peripheral)
        logger.info("Connecting to selected device")
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === self.peripheral else { return }
        peripheral.delegate = self
        connectionDeadline = .now + Self.connectionTimeout
        startPolling(peripheral)
        updateScanning()
        logger.info("Connected to selected device")
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        fallBackToScan("Connection failed")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        fallBackToScan("Device disconnected")
    }

    // Keep the read interval shorter than even a one-second signal-loss timeout.
    private var pollInterval: TimeInterval { min(2, Double(config.signalTimeout) / 2) }

    private func startPolling(_ peripheral: CBPeripheral) {
        pollTimer?.invalidate()
        peripheral.readRSSI()
        let first = Date(timeIntervalSinceNow: pollInterval)
        let poll = Timer(fire: first, interval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.peripheral?.readRSSI() }
        }
        pollTimer = poll
        RunLoop.main.add(poll, forMode: .common)
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard peripheral === self.peripheral else { return }
        let rssi = RSSI.intValue
        guard error == nil, (-127 ... -1).contains(rssi) else {
            fallBackToScan("RSSI read failed")
            return
        }
        let now = ContinuousClock.now
        connectionDeadline = now + Self.connectionTimeout
        recordSignal(id: peripheral.identifier, name: config.device?.name, rssi: rssi, at: now)
    }

    private func disconnect() {
        pollTimer?.invalidate()
        pollTimer = nil
        connectionDeadline = nil
        retryAfter = nil
        guard let peripheral else { return }
        self.peripheral = nil
        peripheral.delegate = nil
        if let central, central.state == .poweredOn, peripheral.state != .disconnected {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    private func fallBackToScan(_ reason: String) {
        logger.info("\(reason), resuming passive scan")
        disconnect()
        retryAfter = .now + Self.retryDelay
        updateScanning()
    }

    private func recordSignal(id: UUID, name: String?, rssi: Int, at now: ContinuousClock.Instant) {
        if isBrowsing {
            let device = BluetoothDevice(id: id, name: name ?? readings[id]?.device.name)
            readings[id] = Reading(device: device, rssi: rssi, seen: now)
        }
        guard id == target else { return }
        let previous = proximity.state
        let firstReading = proximity.average == nil
        proximity.receive(rssi, threshold: config.threshold, at: now)
        if firstReading || proximity.state != previous, let average = proximity.average {
            logger.info("Signal \(proximity.state), RSSI=\(rssi), average=\(average) dBm")
        }
    }

    private func refresh() {
        let now = ContinuousClock.now
        if let connectionDeadline, now >= connectionDeadline {
            fallBackToScan("Connection or RSSI read timed out")
        }
        if isBrowsing {
            readings = readings.filter { now - $0.value.seen < .seconds(15) }
            // Keep rows in place while the user points at a device.
            let known = Set(devices.map(\.id))
            devices = devices.compactMap { readings[$0.id] } +
                readings.values.filter { !known.contains($0.id) }.sorted { $0.rssi > $1.rssi }
            onMenuRefresh?()
        }
        guard let average = proximity.average, let reason = proximity.check(at: now, config: config) else { return }
        let seconds = reason == .weakSignal ? config.weakDelay : config.signalTimeout
        logger.info("Requesting screen lock: \(reason) for \(seconds)s, average=\(average) dBm, threshold=\(config.threshold) dBm")
        let result = lockScreenNow()
        lockFailed = result != 0
        if lockFailed { logger.error("Screen lock request failed, code=\(result)") }
    }
}
