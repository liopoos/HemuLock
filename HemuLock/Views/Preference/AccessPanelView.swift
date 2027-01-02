//
//  AccessPanelView.swift
//  HemuLock
//
//  Created by HemuLock contributors on 2027/1/2.
//

import AppKit
import Network
import SwiftUI
import SystemConfiguration

struct AccessPanelView: View {
    @Environment(AppStateContainer.self) private var state
    @State private var port = ""
    @State private var lanIP: String?
    @State private var confirmReset = false

    var body: some View {
        @Bindable var state = state
        let config = state.appConfig.access
        let status = state.accessServer.state
        Form {
            Section {
                Toggle("ACCESS_ENABLE".localized, isOn: $state.isAccessEnabled)
                LabeledContent("ACCESS_STATUS".localized) {
                    Text(status.rawValue.localized)
                        .foregroundStyle(status == .failed || status == .portInUse ? Color.red : Color.secondary)
                }
                portRow
                Toggle("ACCESS_LAN".localized, isOn: $state.appConfig.access.allowsLAN)
            }

            Section {
                if let token = state.appConfig.credentials.accessToken {
                    LabeledContent("ACCESS_TOKEN".localized) {
                        Text(verbatim: "••••••••").foregroundStyle(.secondary)
                        Button("ACCESS_COPY".localized) { copy(token.uuidString) }
                        Button("ACCESS_RESET".localized) { confirmReset = true }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ACCESS_TOKEN".localized)
                        Text("ACCESS_GENERATE_HINT".localized).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } footer: {
                Text(verbatim: "Authorization: Bearer <token>")
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("ACCESS_ENDPOINTS".localized) {
                if !config.allowsLAN {
                    address("ACCESS_LOCAL_ADDRESS", host: "127.0.0.1")
                } else if let lanIP {
                    address("ACCESS_LAN_ADDRESS", host: lanIP)
                } else {
                    LabeledContent("ACCESS_LAN_ADDRESS".localized, value: "ACCESS_NO_LAN_IP".localized)
                }
                LabeledContent("ACCESS_SYSTEM_STATUS".localized) { Text(verbatim: "GET \(AccessAPI.statusPath)") }
                LabeledContent("ACCESS_INFO".localized) { Text(verbatim: "GET \(AccessAPI.infoPath)") }
            }
            .textSelection(.enabled)
        }
        .onChange(of: config.port, initial: true) { _, value in port = String(value) }
        .task(id: config.allowsLAN) {
            guard config.allowsLAN else { return }
            for await path in NWPathMonitor() {
                lanIP = lanAddress(on: path)
            }
        }
        .alert("ACCESS_RESET_CONFIRM".localized, isPresented: $confirmReset) {
            Button("ACCESS_RESET".localized, role: .destructive) { state.appConfig.credentials.accessToken = UUID() }
            Button("CANCEL".localized, role: .cancel) {}
        }
    }

    private var portRow: some View {
        let value = UInt16(port).flatMap { $0 > 0 ? $0 : nil }
        return LabeledContent("ACCESS_PORT".localized) {
            if value == nil {
                Text("ACCESS_INVALID_PORT".localized).foregroundStyle(.red)
            }
            TextField("ACCESS_PORT".localized, text: $port)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 65)
            Button("ACCESS_APPLY".localized) {
                if let value { state.appConfig.access.port = value }
            }
            .disabled(value == nil || value == state.appConfig.access.port)
        }
    }

    private func lanAddress(on path: NWPath) -> String? {
        // A VPN can own the default route without providing a LAN address.
        for interface in path.availableInterfaces where interface.type == .wifi || interface.type == .wiredEthernet {
            let key = SCDynamicStoreKeyCreateNetworkInterfaceEntity(nil, kSCDynamicStoreDomainState,
                                                                   interface.name as CFString, kSCEntNetIPv4)
            let ipv4 = SCDynamicStoreCopyValue(nil, key) as? [String: Any]
            if let addresses = ipv4?[kSCPropNetIPv4Addresses as String] as? [String], let ip = addresses.first {
                return ip
            }
        }
        return nil
    }

    private func address(_ title: String, host: String) -> some View {
        let url = "http://\(host):\(state.appConfig.access.port)"
        return LabeledContent(title.localized) {
            Text(verbatim: url).lineLimit(1).truncationMode(.middle)
            Button("ACCESS_COPY".localized) { copy(url) }
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}
