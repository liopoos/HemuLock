//
//  WebhookPanelView.swift
//  HemuLock
//
//  Created by GitHub Copilot on 2026/1/1.
//

import SwiftUI

struct WebhookPanelView: View {
    @Environment(AppStateContainer.self) private var state

    var body: some View {
        @Bindable var state = state
        TextField("WEBHOOK_URL".localized, text: $state.appConfig.webhookConfig.url)
            .disableAutocorrection(true)
        TextField("WEBHOOK_TIMEOUT_SECONDS".localized, value: Binding(
            get: { state.appConfig.webhookConfig.timeout },
            set: { if $0 > 0 { state.appConfig.webhookConfig.timeout = $0 } }
        ), format: .number)
        Toggle("WEBHOOK_INCLUDE_SYSTEM_INFO".localized, isOn: $state.appConfig.webhookConfig.includeSystemInfo)
    }
}
