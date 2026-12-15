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
            etsyMessage = "Versandstatus wird geprüft …"
            let check = try await api.checkMissing(orderBatch.orders, open: entries, session: session)
            try Task.checkCancellation()
            guard !shippingBusy, !dhlBusy else { etsyMessage = "Bitte nach dem Versand erneut abrufen."; return }
            let known = Set(orderBatch.orders.map(\.orderID))
            var seen = printedOrderIDs
            let updates = entries.filter { seen.insert($0.orderID).inserted }
            let fresh = updates.filter { !known.contains($0.orderID) }
            let before = orderBatch.orders.count
            if !updates.isEmpty || !check.closed.isEmpty {
                guard orderBatch.add(updates, removing: check.closed) else {
                    etsyMessage = orderBatch.storageError ?? "Import fehlgeschlagen."
                    return
                }
                if !orderBatch.orders.contains(where: { $0.id == selectedBatchID }) {
                    selectedBatchID = orderBatch.orders.first?.id
                }
            }
            let removed = before + fresh.count - orderBatch.orders.count
            let missing = fresh.filter { !$0.addressReady }.count
            etsyMessage = "\(fresh.count) neu"
            if removed > 0 { etsyMessage += " · \(removed) bei Etsy abgeschlossen oder storniert" }
            if check.unresolved > 0 { etsyMessage += " · \(check.unresolved) ungeklärt" }
            if missing > 0 { etsyMessage += " · \(missing) Adressen prüfen" }
            etsyMessage += " · " + Date().formatted(date: .omitted, time: .shortened)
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
    @State private var customRedirect = ""
    @State private var useCustomRedirect = false
    @State private var copied = false
    private var redirect: String { useCustomRedirect ? customRedirect : EtsyLogin.centralCallback }
    @State private var callback = ""
    @State private var disconnect = false

    var body: some View {
        Section("Etsy Open API · Lesezugriff") {
            if !connected.isEmpty {
                Label(connected, systemImage: "checkmark.circle")
                Toggle("Beim Öffnen von Versand neue Bestellungen abrufen", isOn: $automatic)
                Text("Erledigte und stornierte Bestellungen verschwinden beim Abruf aus „Versand“. Sendungsnummern kannst du im Label-Verlauf kopieren und bei Etsy eintragen.")
                    .font(.callout).foregroundStyle(.secondary)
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
                Text(store.etsyLogin?.redirect == EtsyLogin.centralCallback
                     ? "Bei Etsy freigeben. Falls der Browser nicht zurückwechselt, auf der Rückleitungsseite „Link kopieren“ wählen und den Link hier einfügen."
                     : "Bei Etsy freigeben. Falls der Browser nicht zurückwechselt, die vollständige Rückleitungsadresse hier einfügen.")
                SecureField("Rückleitung mit Code", text: $callback)
                HStack {
                    Button("Anmeldung abschließen") {
                        if let url = URL(string: callback.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            store.finishEtsyLogin(url)
                        } else { store.etsyMessage = EtsyFailure.callback.localizedDescription }
                        callback = ""
                    }.disabled(callback.isEmpty)
                    Button("Abbrechen") { store.etsyLogin = nil; callback = ""; store.etsyMessage = "" }
                }
            } else {
                Group {
                    Link("Eigene Etsy-App verwalten", destination: URL(string: "https://www.etsy.com/developers/your-apps")!)
                    Text("Diese Callback-URL einmal in deiner Etsy-App registrieren. Sie gilt für alle Firmen mit demselben Keystring.")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack {
                        if useCustomRedirect {
                            TextField("HTTPS-Rückleitung", text: $customRedirect)
                        } else {
                            Text(EtsyLogin.centralCallback).textSelection(.enabled).font(.callout.monospaced())
                        }
                        Spacer()
                        Button(copied ? "Kopiert" : "URL kopieren", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            copied = NSPasteboard.general.setString(redirect, forType: .string)
                        }.disabled(redirect.isEmpty)
                    }.onChange(of: redirect) { copied = false }
                    DisclosureGroup("Erweitert") {
                        Toggle("Eigene HTTPS-Rückleitung verwenden", isOn: $useCustomRedirect)
                        Link("Einrichtungsanleitung", destination: URL(string: "https://github.com/ni920/LabelHelper/tree/main/docs/etsy")!)
                    }
                    TextField("Keystring", text: $key)
                    SecureField("Shared Secret", text: $secret)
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
