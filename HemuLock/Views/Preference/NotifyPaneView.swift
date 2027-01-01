//
//  NotifyPaneView.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import SwiftUI
import UserNotifications

struct NotifyPanelView: View {
    @Environment(AppStateContainer.self) private var state

    @State private var draft = ServiceCredentials()

    var body: some View {
        @Bindable var state = state
        Form {
            Section("NOTIFY_SCOPE_TITLE".localized) {
                Toggle("NOTIFY_SCOPE_EVENTS".localized, isOn: $state.appConfig.isNotifyForEvents)
                Toggle("NOTIFY_SCOPE_KEEP_AWAKE".localized, isOn: $state.appConfig.isNotifyForKeepAwake)
            }
            Section {
                Picker("NOTIFY_CHANNEL".localized, selection: $state.appConfig.notifyType) {
                    ForEach(Notify.allCases, id: \.tag) { service in
                        Text(service.name).tag(service.tag)
                    }
                }
                switch state.appConfig.notifyType {
                case Notify.pushover.tag:
                    CredentialField("PUSHOVER_TOKEN", draft: $draft, key: \.pushoverToken)
                    CredentialField("PUSHOVER_USER", draft: $draft, key: \.pushoverUser)
                    TextField("PUSHOVER_DEVICE".localized, text: $state.appConfig.notifyConfig.pushover.device)
                case Notify.bark.tag:
                    TextField("BARK_SERVER".localized, text: $state.appConfig.notifyConfig.bark.server)
                    CredentialField("BARK_KEY", draft: $draft, key: \.barkKey)
                    Toggle("NOTIFY_BARK_CRITICAL".localized, isOn: $state.appConfig.notifyConfig.bark.critical)
                case Notify.webhook.tag:
                    WebhookPanelView()
                default:
                    EmptyView()
                }
                if state.appConfig.notifyType != Notify.none.tag {
                    Button("NOTIFY_TEST".localized) {
                        state.commit(&draft)
                        Task { state.feedback = await state.testNotification() }
                    }
                }
            }
            Section("LOCAL_NOTIFICATIONS".localized) {
                Text("LOCAL_NOTIFICATION_HINT".localized).foregroundStyle(.secondary)
                switch state.notificationStatus {
                case .notDetermined:
                    Button("REQUEST_ACCESS".localized) {
                        Task { await state.refreshNotifications(request: true) }
                    }
                case .denied:
                    Text("NOTIFICATIONS_DENIED".localized)
                default:
                    Text("NOTIFICATIONS_ALLOWED".localized)
                }
            }
        }
        .task { await state.refreshNotifications() }
    }
}

private struct CredentialField: View {
    @Environment(AppStateContainer.self) private var state
    @Binding private var draft: ServiceCredentials
    @FocusState private var focused: Bool
    private let label: String
    private let key: WritableKeyPath<ServiceCredentials, String?>

    init(_ label: String, draft: Binding<ServiceCredentials>, key: WritableKeyPath<ServiceCredentials, String?>) {
        self.label = label.localized
        _draft = draft
        self.key = key
    }

    var body: some View {
        SecureField(label, text: Binding(
            get: { draft[keyPath: key] ?? state.appConfig.credentials[keyPath: key] ?? "" },
            set: { draft[keyPath: key] = $0 }
        ))
        .focused($focused)
        .onChange(of: focused) { if !focused { state.commit(&draft) } }
        .onSubmit { state.commit(&draft) }
        .onDisappear { state.commit(&draft) }
    }
}
