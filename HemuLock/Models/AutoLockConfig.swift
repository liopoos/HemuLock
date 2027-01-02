//
//  AutoLockConfig.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/1.
//

import Foundation

struct AutoLockConfig: Codable, Equatable, Sendable {
    enum Mode: String, Codable, Sendable {
        case active, passive
    }

    static let thresholds = -100 ... -40
    static let timingRange = 1...600

    var isEnabled = false
    var mode = Mode.active
    var device: BluetoothDevice?
    var threshold = -80
    var weakDelay = 5
    var signalTimeout = 60
}

extension AutoLockConfig {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        mode = try values.decodeIfPresent(Mode.self, forKey: .mode) ?? mode
        device = try values.decodeIfPresent(BluetoothDevice.self, forKey: .device)
        threshold = try values.decode(Int.self, forKey: .threshold)
        weakDelay = try values.decodeIfPresent(Int.self, forKey: .weakDelay) ?? weakDelay
        signalTimeout = try values.decodeIfPresent(Int.self, forKey: .signalTimeout) ?? signalTimeout
        guard Self.thresholds.contains(threshold), Self.timingRange.contains(weakDelay),
              Self.timingRange.contains(signalTimeout) else {
            throw CocoaError(.coderReadCorrupt)
        }
    }
}

struct BluetoothDevice: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String?

    var shortID: String { String(id.uuidString.prefix(6)) }
    var title: String { "\(name ?? "BLE") · \(shortID)" }
}

struct Proximity {
    enum State { case waiting, nearby, weak }
    enum LockReason { case weakSignal, signalLost }

    private(set) var state = State.waiting
    private(set) var average: Double?
    private var samples: [Int] = []
    private var lastSeen: ContinuousClock.Instant?
    private var weakSince: ContinuousClock.Instant?

    mutating func receive(_ rssi: Int, threshold: Int, at now: ContinuousClock.Instant) {
        lastSeen = now
        samples.append(rssi)
        if samples.count > 5 { samples.removeFirst() }
        let strength = Double(samples.reduce(0, +)) / Double(samples.count)
        average = strength

        if strength >= Double(threshold) {
            state = .nearby
            weakSince = nil
        } else if state == .nearby {
            state = .weak
            weakSince = now
        }
    }

    mutating func check(at now: ContinuousClock.Instant, config: AutoLockConfig) -> LockReason? {
        guard let lastSeen else { return nil }
        if now - lastSeen >= .seconds(config.signalTimeout) {
            let wasNearby = state != .waiting
            self = Proximity()
            return wasNearby ? .signalLost : nil
        }
        // A single weak packet followed by silence uses the signal-loss timeout.
        if let weakSince, lastSeen - weakSince >= .seconds(config.weakDelay) {
            self = Proximity()
            return .weakSignal
        }
        return nil
    }
}
