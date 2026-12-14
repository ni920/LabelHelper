import SwiftUI

struct UpdatesView: View {
    @EnvironmentObject private var center: UpdateCenter
    @EnvironmentObject private var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Form {
            Section("Label Helper · \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")") {
                Toggle("Beim Start und alle vier Stunden nach Updates suchen", isOn: $center.automatic)
                Toggle("Automatisch laden und beim Beenden installieren", isOn: $center.install)
                    .disabled(!center.automatic)
                LabeledContent("Letzte erfolgreiche Suche", value: center.lastSuccess?.formatted() ?? "Noch nicht erfasst")
                HStack {
                    Text(center.result).foregroundStyle(.secondary)
                    Spacer()
                    UpdateButton(center: center, store: store)
                }
                DisclosureGroup("Protokoll") {
                    ForEach(center.events.indices, id: \.self) { Text(center.events[$0]).font(.callout) }
                }
            }
            Section("Etsy-Erweiterung · \(center.bundled)") {
                Label(center.extensionStatus, systemImage: center.extensionError ? "exclamationmark.triangle" : "folder")
                ForEach(["Chrome", "Safari"], id: \.self) { browser in
                    let id = browser.lowercased()
                    let version = UserDefaults.standard.string(forKey: "extensionVersion." + id)
                    let date = UserDefaults.standard.object(forKey: "extensionSeen." + id) as? Date
                    LabeledContent(browser) {
                        if let version, let date {
                            Text("\(version) · zuletzt gemeldet am \(date.formatted())")
                            if version.compare(center.bundled, options: .numeric) == .orderedAscending {
                                Label("Veraltet", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                            }
                        } else { Text("Version noch nicht gemeldet").foregroundStyle(.secondary) }
                    }
                }
                if let date = UserDefaults.standard.object(forKey: "unversionedTransfer") as? Date {
                    Text("Letzte Übertragung ohne Versionsangabe am \(date.formatted()).").font(.callout)
                }
                Text("Label Helper aktualisiert den eingerichteten Ordner beim Start. In Chrome ältere Versionen einmal unter chrome://extensions neu laden. Ab 0.8.0 prüft die Erweiterung beim Öffnen oder Aktivieren der Etsy-Bestellseite auf neue Dateien. Nach einem Wechsel Etsy neu laden. In Safari die temporäre Erweiterung erneut hinzufügen. Die nächste Etsy-Übernahme meldet die geladene Version.")
                    .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Browser einrichten …") { openWindow(id: "browser-extension-setup") }
                    Button("Dateien prüfen", action: center.syncFiles)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Updates & Erweiterungen")
        .onAppear { center.syncFiles() }
        .onChange(of: phase) { _, value in if value == .active { center.syncFiles() } }
    }
}
