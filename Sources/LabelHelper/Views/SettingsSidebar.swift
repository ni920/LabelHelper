import SwiftUI

extension AppStore.SettingsSection {
    var title: String {
        switch self {
        case .general: "Absender"
        case .companies: "Firmen & Profile"
        case .catalog: "Produktkatalog"
        case .etsy: "Etsy"
        case .dhl: "DHL"
        case .printer: "Drucker"
        case .paper: "Papier & Format"
        case .stamps: "Briefmarken"
        case .updates: "Updates"
        case .extensions: "Erweiterungen"
        case .data: "Datensicherung"
        case .setup: "Browser einrichten"
        }
    }

    var symbol: String {
        switch self {
        case .general: "person.text.rectangle"
        case .companies: "building.2"
        case .catalog: "tag"
        case .etsy: "storefront"
        case .dhl: "shippingbox"
        case .printer: "printer"
        case .paper: "doc"
        case .stamps: "envelope"
        case .updates: "arrow.triangle.2.circlepath"
        case .extensions, .setup: "puzzlepiece.extension"
        case .data: "externaldrive"
        }
    }

    private var keywords: String {
        switch self {
        case .general: "Hersteller Adresse Anschrift Name Straße PLZ Ort Land"
        case .companies: "Firma Profil wechseln anlegen importieren exportieren umbenennen Shop"
        case .catalog: "Produktetiketten Produktprofil Varianten Artikel neu laden Profilordner"
        case .etsy: "Shop verbinden Anmeldung Bestellungen API Keystring Secret Callback Import"
        case .dhl: "Paket Zugang Versand API Schlüssel Sandbox Echtbetrieb E-Mail"
        case .printer: "Bluetooth Verbindung Testdruck Diagnose Geschwindigkeit Druckdichte Qualität"
        case .paper: "Etikettenmaterial Rolle Endlosrolle Schnittlinie Papiervorschub Kalibrierung Testetikett Größe"
        case .stamps: "Porto Frankierung Sendungsnummer Schnittlinien Layout Bündel"
        case .updates: "App Version automatisch installieren Protokoll"
        case .extensions, .setup: "Browser einrichten Chrome Safari Etsy Version"
        case .data: "Backup Datenordner sichern wiederherstellen"
        }
    }

    func matches(_ query: String) -> Bool {
        let terms = title + " " + keywords
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { terms.localizedStandardContains(String($0)) }
    }
}

struct SettingsSidebar: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    private typealias Page = AppStore.SettingsSection

    private var selection: Page {
        store.settingsSection == .setup ? .extensions : store.settingsSection
    }

    private var results: [Page] {
        Page.allCases.filter { $0 != .setup && $0.matches(query) }
    }

    var body: some View {
        VStack(spacing: 8) {
            CompanyChooser()
                .disabled(!store.canSwitchCompany)
                .padding(.horizontal, 12)
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Einstellungen suchen", text: $query)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        if let first = results.first {
                            store.settingsSection = first
                        }
                    }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Suche löschen")
                }
            }
            .padding(8)
            .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    group("Firma", [.general, .companies, .catalog])
                    group("Verbindungen", [.etsy, .dhl])
                    group("Drucken", [.printer, .paper, .stamps])
                    group("System", [.updates, .extensions, .data])
                    if results.isEmpty {
                        Text("Keine Treffer").foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Einstellungen")
        .navigationSplitViewColumnWidth(min: 215, ideal: 235, max: 285)
    }

    @ViewBuilder private func group(_ title: String, _ pages: [Page]) -> some View {
        let matches = pages.filter { $0.matches(query) }
        if !matches.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
                    .accessibilityAddTraits(.isHeader)
                ForEach(matches, id: \.self) { page in
                    Button {
                        store.settingsSection = page
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: page.symbol)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 20)
                            Text(page.title)
                        }
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 31, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(selection == page ? Color.accentColor.opacity(0.17) : .clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityAddTraits(selection == page ? .isSelected : [])
                }
            }
        }
    }
}
