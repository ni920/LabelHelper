import AppKit
import SwiftUI

struct CompanyChooser: View {
    @EnvironmentObject private var companies: Companies
    var body: some View {
        Menu {
            ForEach(companies.profiles) { firm in
                Button { companies.activate(firm.id) } label: {
                    Label(firm.name, systemImage: companies.store.companyID == firm.id ? "checkmark" : "building.2")
                }
            }
            Divider()
            Button("Firmen verwalten") { companies.store.openSettings(.companies) }
        } label: {
            HStack {
                Image(systemName: "building.2")
                Text(companies.current).lineLimit(1).font(.headline)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.padding(.horizontal, 6).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).padding(.vertical, 6)
        .help("Aktive Firma wechseln")
    }
}

struct CompanySettings: View {
    @EnvironmentObject private var companies: Companies
    @ObservedObject var store: AppStore
    @State private var name = ""
    @State private var newName = ""
    @AppStorage("etsyShop") private var shop = ""

    var body: some View {
        Form {
            Section("Aktive Firma") {
                Picker("Firma", selection: Binding(get: { store.companyID }, set: { companies.activate($0, settings: true) })) {
                    ForEach(companies.profiles) { Text($0.name).tag($0.id) }
                }
                HStack {
                    TextField("Profilname", text: $name)
                    Button("Umbenennen") { companies.save(name, create: false) }.disabled(name == companies.current)
                }
                if store.defaults.string(forKey: "etsyConnectedID") == nil {
                    TextField("Shop-Notiz (optional)", text: $shop)
                }
                Text("Absender und Hersteller legst du unter Allgemein fest. Bestellungen, Briefmarken und Verlauf sind je Firma getrennt.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            Section("Weitere Firma") {
                HStack {
                    TextField("Firmenname", text: $newName)
                    Button("Firma anlegen") { companies.save(newName, create: true) }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    Button("Profil exportieren …", action: exportProfile)
                    Button("Als neue Firma importieren …", action: importProfile)
                }
                Text("Enthält Absender, Kontaktdaten, Layouts, Druckeinstellungen und Produktregeln. Zugangsdaten, Bestellungen und Porto bleiben auf diesem Mac.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            EtsySettings(store: store)
            DHLSettings(store: store)
        }
        .disabled(!store.canSwitchCompany)
        .formStyle(.grouped)
        .onAppear { name = companies.current }
    }

    private func exportProfile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = companies.current + ".labelprofile"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try CompanyArchive.encode(name: companies.current, defaults: store.defaults, catalog: store.productProfileURL)
                .write(to: url, options: .atomic)
        } catch { companies.error = error.localizedDescription }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let archive = try CompanyArchive(data: Data(contentsOf: url))
            var name = archive.name
            var number = 2
            while companies.profiles.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                name = String(archive.name.prefix(70)) + " (\(number))"
                number += 1
            }
            companies.save(name, create: true, archive: archive)
        } catch { companies.error = error.localizedDescription }
    }
}
