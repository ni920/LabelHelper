import SwiftUI
import LabelCore

extension AppStore {
    var etsyVault: EtsyVault { EtsyVault(companyID: companyID) }

    func finishEtsyLogin(_ url: URL) {
        guard let login = etsyLogin, !etsyBusy else { return }
        do {
            let code = try login.code(url)
            etsyLogin = nil
            etsyBusy = true
            etsyMessage = "Shop wird geprüft …"
            Task {
                defer { etsyBusy = false }
                do {
                    etsyCandidate = try await EtsyAPI(key: login.key, secret: login.secret).connect(login, code: code)
                    etsyMessage = "Bitte den Shop für diese Firma bestätigen."
                } catch { etsyMessage = error.localizedDescription }
            }
        } catch { etsyMessage = error.localizedDescription }
    }

    func fetchEtsyOrders() async {
        guard canSwitchCompany, let shopID = defaults.string(forKey: "etsyConnectedID") else { return }
        etsyBusy = true
        etsyMessage = "Bestellungen werden abgerufen …"
        defer { etsyBusy = false }
        do {
            var session = try etsyVault.read()
            guard String(session.shop.shop_id) == shopID else { throw EtsyFailure.account }
            let api = EtsyAPI(key: session.key, secret: session.secret)
            if session.expires.timeIntervalSinceNow < 90 {
                session = try await api.refresh(session)
                try etsyVault.save(session)
            }
            let entries = try await api.orders(session)
            try Task.checkCancellation()
            guard !shippingBusy else { etsyMessage = "Bitte nach dem Druck erneut abrufen."; return }
            let known = printedOrderIDs.union(orderBatch.orders.map(\.orderID))
            var seen = known
            let fresh = entries.filter { seen.insert($0.orderID).inserted }
            let before = orderBatch.orders.count
            if !fresh.isEmpty {
                guard orderBatch.add(fresh) else { etsyMessage = orderBatch.storageError ?? "Import fehlgeschlagen."; return }
                if selectedBatchID == nil { selectedBatchID = orderBatch.orders.first?.id }
            }
            let count = orderBatch.orders.count - before
            let missing = fresh.filter { !$0.recipient.isComplete || $0.recipient.country.isEmpty }.count
            etsyMessage = "\(count) neu · " + Date().formatted(date: .omitted, time: .shortened)
            if missing > 0 { etsyMessage += " · \(missing) Adressen prüfen" }
        } catch { etsyMessage = Task.isCancelled ? "" : error.localizedDescription }
    }
}

struct EtsySettings: View {
    @ObservedObject var store: AppStore
    @EnvironmentObject private var companies: Companies
    @AppStorage("etsyConnectedName") private var connected = ""
    @AppStorage("etsyAutoImport") private var automatic = false
    @State private var key = ""
    @State private var secret = ""
    @State private var redirect = ""
    @State private var callback = ""
    @State private var setup = false
    @State private var disconnect = false

    var body: some View {
        Section("Etsy Open API · Lesezugriff") {
            if !connected.isEmpty {
                Label(connected, systemImage: "checkmark.circle")
                Toggle("Beim Öffnen von Versand neue Bestellungen abrufen", isOn: $automatic)
                HStack {
                    Button("Jetzt abrufen") { Task { await store.fetchEtsyOrders() } }
                    Button("Verbindung trennen …") { disconnect = true }
                }
                .confirmationDialog("Etsy-Zugang für diese Firma vom Mac entfernen?", isPresented: $disconnect) {
                    Button("Lokal trennen", role: .destructive) {
                        do {
                            try store.etsyVault.remove()
                            connected = ""
                            store.defaults.removeObject(forKey: "etsyConnectedID")
                            store.etsyMessage = ""
                            automatic = false
                        } catch { store.etsyMessage = error.localizedDescription }
                    }
                } message: { Text("Importierte Bestellungen bleiben erhalten. Die Freigabe kannst du zusätzlich bei Etsy widerrufen.") }
            } else if let candidate = store.etsyCandidate {
                Text("Shop „\(candidate.shop.shop_name)“ mit Firma „\(companies.current)“ verbinden?")
                HStack {
                    Button("Zuordnung bestätigen") {
                        do {
                            try store.etsyVault.save(candidate)
                            store.defaults.set(String(candidate.shop.shop_id), forKey: "etsyConnectedID")
                            connected = candidate.shop.shop_name
                            store.etsyCandidate = nil
                            store.etsyMessage = ""
                            Task { await store.fetchEtsyOrders() }
                        } catch { store.etsyMessage = error.localizedDescription }
                    }
                    Button("Abbrechen") { store.etsyCandidate = nil; store.etsyMessage = "" }
                }
            } else if store.etsyLogin != nil {
                Text("Bei Etsy freigeben. Falls der Browser nicht zurückwechselt, die vollständige Rückleitungsadresse aus der Adressleiste hier einfügen.")
                SecureField("Rückleitung mit Code", text: $callback)
                HStack {
                    Button("Anmeldung abschließen") {
                        if let url = URL(string: callback) { store.finishEtsyLogin(url) }
                        callback = ""
                    }.disabled(callback.isEmpty)
                    Button("Abbrechen") { store.etsyLogin = nil; callback = ""; store.etsyMessage = "" }
                }
            } else {
                DisclosureGroup("API-Zugang einrichten", isExpanded: $setup) {
                    Link("Eigene Etsy-App verwalten", destination: URL(string: "https://www.etsy.com/developers/your-apps")!)
                    Link("Anleitung und Rückleitungsseite", destination: URL(string: "https://github.com/ni920/LabelHelper/tree/main/docs/etsy")!)
                    Text("Verwende eine eigene bei Etsy registrierte HTTPS-Rückleitung. Die App speichert die Zugangsdaten im Schlüsselbund dieser Firma.")
                    TextField("Keystring", text: $key)
                    SecureField("Shared Secret", text: $secret)
                    TextField("HTTPS-Rückleitung", text: $redirect)
                    Button("Bei Etsy anmelden …") {
                        do {
                            let login = try EtsyLogin(key: key, secret: secret, redirect: redirect)
                            guard NSWorkspace.shared.open(login.authorizationURL) else { throw EtsyFailure.setup }
                            store.etsyMessage = ""
                            store.etsyLogin = login
                            secret = ""
                        } catch { store.etsyMessage = error.localizedDescription }
                    }.disabled(key.isEmpty || secret.isEmpty || redirect.isEmpty)
                }
            }
            if !store.etsyMessage.isEmpty { Text(store.etsyMessage).foregroundStyle(.secondary) }
            Text("Importiert neue bezahlte, unversandte Bestellungen. Vorhandene Aufträge bleiben unverändert. Etsy kann Adressen einschränken.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct EtsySyncBar: View {
    @ObservedObject var store: AppStore
    @AppStorage("etsyConnectedName") private var connected = ""
    @AppStorage("etsyAutoImport") private var automatic = false

    var body: some View {
        if !connected.isEmpty {
            HStack {
                Label(connected, systemImage: "storefront").lineLimit(1)
                Text(store.etsyMessage).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Etsy abrufen", systemImage: "arrow.clockwise") {
                    Task { await store.fetchEtsyOrders() }
                }.disabled(!store.canSwitchCompany)
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .task { if automatic { await store.fetchEtsyOrders() } }
        }
    }
}
