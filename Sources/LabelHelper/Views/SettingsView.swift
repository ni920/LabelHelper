import AppKit
import LabelCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appStore: AppStore

    var body: some View {
        page
            .id(appStore.settingsSection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(appStore.settingsSection.title)
    }

    @ViewBuilder private var page: some View {
        switch appStore.settingsSection {
        case .companies: CompanySettings(store: appStore)
        case .general, .catalog, .data: GeneralSettingsView(appStore: appStore)
        case .printer, .paper, .stamps: PrinterSettingsView(appStore: appStore)
        case .etsy, .dhl:
            Form {
                if appStore.settingsSection == .etsy {
                    EtsySettings(store: appStore)
                } else {
                    DHLSettings(store: appStore)
                }
            }
            .disabled(!appStore.canSwitchCompany)
            .formStyle(.grouped)
        case .updates, .extensions: UpdatesView()
        case .setup: BrowserExtensionSetupView { appStore.settingsSection = .extensions }
        }
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var appStore: AppStore
    @AppStorage("automaticBackup") private var automaticBackup = false
    @State private var restoreURL: URL?
    @State private var dataStatus: String?
    @State private var dataError: String?

    var body: some View {
        Form {
            if appStore.settingsSection == .general {
                Section("Absender und Standardhersteller") {
                    TextField("Name oder Firma", text: $appStore.senderName)
                    TextField("Straße und Hausnummer", text: $appStore.senderStreet)
                    HStack {
                        TextField("PLZ", text: $appStore.senderPostalCode)
                            .frame(width: 90)
                        TextField("Ort", text: $appStore.senderCity)
                    }
                    TextField("Land", text: $appStore.senderCountry)
                }
            }
            if appStore.settingsSection == .catalog {
                Section("Produktetiketten") {
                    Toggle("Lokales Produktprofil verwenden", isOn: $appStore.productProfileEnabled)
                    if let profile = appStore.productProfile {
                        LabeledContent(profile.name, value: "\(profile.products.count) Produkte · \(profile.variants.count) Varianten")
                    } else if let error = appStore.productProfileError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    } else {
                        Text("Freie Eingabe und gemerkte Zuordnungen. Für einen eigenen Katalog lege Produktprofil.json im Datenordner ab.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Profilordner öffnen") { NSWorkspace.shared.open(appStore.applicationDataLocation.rootURL) }
                        Button("Neu laden", action: appStore.reloadProductProfile).disabled(!appStore.productProfileEnabled)
                    }
                }
            }
            if appStore.settingsSection == .data {
                Section("Daten") {
                    Toggle("Beim Start einmal täglich lokal sichern", isOn: $automaticBackup)
                        .disabled(!appStore.canManageApplicationData)
                        .onChange(of: automaticBackup) { _, enabled in if enabled { appStore.backupIfEnabled() } }
                    if automaticBackup {
                        Button("Automatische Sicherungen anzeigen") {
                            NSWorkspace.shared.open(ApplicationDataManager.automaticBackupDirectory(for: appStore.applicationDataLocation.rootURL))
                        }
                        Text("Die letzten sieben Sicherungen bleiben auf diesem Mac. Sie enthalten auch Adressen und Briefmarken.").font(.callout)
                        if let error = appStore.backupError { Text(error).foregroundStyle(.red) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Button("Datenordner anzeigen", action: revealDataDirectory)
                            Button("Datensicherung erstellen …", action: createBackup)
                        }
                        Button("Datensicherung wiederherstellen …", action: chooseBackupToRestore)
                    }
                    .disabled(!appStore.canManageApplicationData)
                    if !appStore.canManageApplicationData {
                        Label("Datensicherungen sind während eines Druckablaufs gesperrt.", systemImage: "printer")
                            .font(.callout)
                    }
                    if let dataStatus {
                        Label(dataStatus, systemImage: "checkmark.circle")
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                    if let dataError {
                        Label(dataError, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Datensicherung wiederherstellen?", isPresented: Binding(
            get: { restoreURL != nil },
            set: { if !$0 { restoreURL = nil } }
        )) {
            Button("Abbrechen", role: .cancel) { restoreURL = nil }
            Button("Wiederherstellen und beenden", role: .destructive) {
                guard let url = restoreURL else { return }
                restoreURL = nil
                restoreBackup(from: url)
            }
        } message: {
            Text("Der aktuelle Datenstand wird vorher automatisch gesichert. Danach beendet sich Label Helper, damit beim nächsten Start ausschließlich die wiederhergestellten Daten geladen werden.")
        }
    }

    private func revealDataDirectory() {
        NSWorkspace.shared.activateFileViewerSelecting([appStore.applicationDataLocation.rootURL])
    }

    private func createBackup() {
        guard appStore.canManageApplicationData, let destination = chooseDirectory(
            title: "Speicherort für die Datensicherung wählen",
            prompt: "Hier sichern"
        ) else { return }
        dataStatus = nil
        dataError = nil
        let scoped = destination.startAccessingSecurityScopedResource()
        defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
        do {
            let backup = try ApplicationDataManager.createBackup(
                of: appStore.applicationDataLocation.rootURL,
                in: destination
            )
            dataStatus = "Datensicherung erstellt: \(backup.path)"
            NSWorkspace.shared.activateFileViewerSelecting([backup])
        } catch {
            dataError = error.localizedDescription
        }
    }

    private func chooseBackupToRestore() {
        guard appStore.canManageApplicationData else { return }
        restoreURL = chooseDirectory(
            title: "Label-Helper-Datensicherung auswählen",
            prompt: "Auswählen"
        )
    }

    private func restoreBackup(from backup: URL) {
        dataStatus = nil
        dataError = nil
        let scoped = backup.startAccessingSecurityScopedResource()
        defer { if scoped { backup.stopAccessingSecurityScopedResource() } }
        do {
            _ = try ApplicationDataManager.restoreBackup(
                from: backup,
                to: appStore.applicationDataLocation.rootURL
            )
            NSApp.terminate(nil)
        } catch {
            dataError = error.localizedDescription
        }
    }

    private func chooseDirectory(title: String, prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = prompt
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}
