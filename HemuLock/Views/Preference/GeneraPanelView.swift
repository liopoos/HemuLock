//
//  GeneraPanelView.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct GeneraPanelView: View {
    // The sandbox home points to the app container, but Finder expands ~ to the user's home.
    private static let userHome = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }

    @Environment(AppStateContainer.self) private var state
    @State private var includeCredentials = false
    @State private var confirmExport = false
    @State private var importing = false
    @State private var exporting = false
    @State private var document: JSONDocument?
    @State private var pendingImport: ConfigurationBackup?
    @State private var confirmImport = false
    @State private var databaseDirectory: URL?

    var body: some View {
        @Bindable var state = state
        Form {
            Section {
                Toggle("LAUNCH_AT_LOGIN".localized, isOn: Binding(
                    get: { state.loginStatus == .enabled }, set: state.setLaunchAtLogin
                ))
                if state.loginStatus == .requiresApproval {
                    Button("APPROVE_LOGIN".localized) { SMAppService.openSystemSettingsLoginItems() }
                }
                Toggle("SET_SCRIPT".localized, isOn: $state.appConfig.isExecScript)
            }
            Section("CONFIGURATION_MANAGEMENT".localized) {
                Toggle("INCLUDE_CREDENTIALS".localized, isOn: $includeCredentials)
                    .disabled(state.settingsError != nil)
                HStack {
                    Button("EXPORT_CONFIG".localized) {
                        if includeCredentials { confirmExport = true } else { export(false) }
                    }
                    Button("IMPORT_CONFIG".localized) { importing = true }
                }
                .disabled(state.settingsError != nil)
            }
            Section {
                folderRow("DATABASE_FOLDER".localized, url: databaseDirectory)
                folderRow("SCRIPT_FOLDER".localized, url: ScriptManager.shared.getPath())
                folderRow("LOG_FOLDER".localized, url: LogManager.shared.getLogsDirectory())
            }
            Link("PROJECT_PAGE".localized, destination: URL(string: "https://github.com/liopoos/HemuLock")!)
        }
        .task {
            do { databaseDirectory = try await RecordRepository.shared.databaseDirectory() }
            catch { state.feedback = "HISTORY_ERROR".localized }
        }
        .alert("PLAINTEXT_WARNING".localized, isPresented: $confirmExport) {
            Button("EXPORT_CONFIG".localized, role: .destructive) { export(true) }
            Button("CANCEL".localized, role: .cancel) { includeCredentials = false }
        }
        .alert("CONFIRM_IMPORT".localized, isPresented: $confirmImport, presenting: pendingImport) { backup in
            Button("IMPORT_CONFIG".localized) { apply(backup) }
            Button("CANCEL".localized, role: .cancel) { pendingImport = nil }
        } message: { backup in
            Text(backup.importSummary)
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "hemulock-config") { result in
            document = nil
            switch result {
            case .success: report("EXPORT_SUCCESS")
            case .failure: report("EXPORT_FAILED")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                pendingImport = try ExportManager.shared.importConfig(from: result.get())
                confirmImport = true
            } catch {
                report("IMPORT_FAILED_MESSAGE")
            }
        }
    }

    private func folderRow(_ title: String, url: URL?) -> some View {
        let path = url?.path(percentEncoded: false) ?? "—"
        let displayPath = Self.userHome.map {
            path.replacingOccurrences(of: $0 + "/", with: "~/", options: .anchored)
        } ?? path

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(verbatim: displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(displayPath)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("OPEN_FOLDER".localized) {
                if let url, !NSWorkspace.shared.open(url) {
                    state.feedback = "OPEN_FAILED".localized
                }
            }
            .fixedSize()
            .disabled(url == nil)
            .accessibilityLabel(String(format: "OPEN_FOLDER_LABEL".localized, title))
        }
    }

    private func export(_ include: Bool) {
        includeCredentials = false
        do {
            document = JSONDocument(data: try ExportManager.shared.exportConfig(state.appConfig, includeCredentials: include))
            exporting = true
        } catch {
            report("EXPORT_FAILED")
        }
    }

    private func apply(_ backup: ConfigurationBackup) {
        pendingImport = nil
        let old = state.appConfig
        state.appConfig = backup.restoring(over: old)
        guard state.settingsError == nil else { return }
        if backup.settings.notifyType == 2 {
            report("SERVICE_RETIRED")
        } else if state.appConfig.requiresCredentials {
            report("CREDENTIALS_REQUIRED")
        } else {
            report("IMPORT_SUCCESS")
        }
    }

    private func report(_ key: String) {
        let message = key.localized
        state.feedback = message
        Task { await SystemNotificationManager.shared.send(message) }
    }
}

private extension ConfigurationBackup {
    var importSummary: String {
        var services: [String] = []
        if credentials?.pushoverToken != nil || credentials?.pushoverUser != nil { services.append("Pushover") }
        if credentials?.barkKey != nil { services.append("Bark") }
        if credentials?.serverCatKey != nil { services.append("ServerCat") }
        if credentials?.accessToken != nil { services.append("ACCESS_TITLE".localized) }
        if services.isEmpty { return "IMPORT_SETTINGS_ONLY".localized }
        return String(format: "IMPORT_SERVICES".localized, services.joined(separator: ", "))
    }
}

private struct JSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
