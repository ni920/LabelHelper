import AppKit
import LabelCore
import SwiftUI

struct DHLSettings: View {
    @ObservedObject var store: AppStore
    @AppStorage("dhlLive") private var live = false
    @AppStorage("dhlEmail") private var email = ""
    @State private var key = ""
    @State private var message = ""
    @State private var deleting = false
    private var account: DHLAccount { DHLAccount(companyID: store.companyID, live: live) }

    var body: some View {
        Section("DHL Private Shipping") {
            Picker("Umgebung", selection: $live) {
                Text("Sandbox").tag(false)
                Text("Echtbetrieb").tag(true)
            }.pickerStyle(.segmented)
                .onChange(of: live) { _, _ in
                    key = ""
                    message = ""
                    store.dhlCatalog = [:]
                }
            TextField("E-Mail für Kaufbestätigung", text: $email)
            SecureField("API-Schlüssel", text: $key)
            HStack {
                Button("Im Schlüsselbund sichern") { update(delete: false) }.disabled(key.isEmpty)
                Button("Schlüssel löschen …", role: .destructive) { deleting = true }
            }
            .confirmationDialog("Schlüssel dieser Firma und Umgebung löschen?", isPresented: $deleting) {
                Button("Schlüssel löschen", role: .destructive) { update(delete: true) }
            }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            Link("Zugang im DHL-Entwicklerportal", destination: URL(string: "https://developer.dhl.com/api-reference/dhl-parcel-de-private-shipping-post-parcel-germany")!)
            Text("Jede Firma hat getrennte Schlüssel für Sandbox und Echtbetrieb. Die Zahlung erfolgt im DHL-Browserfenster.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func update(delete: Bool) {
        do {
            if delete { try account.remove() } else { try account.save(key) }
            key = ""
            store.dhlCatalog = [:]
            message = delete ? "Schlüssel entfernt." : "Schlüssel gespeichert."
        } catch { message = error.localizedDescription }
    }
}

struct DHLView: View {
    @ObservedObject var store: AppStore
    @EnvironmentObject private var companies: Companies
    @AppStorage("dhlLive") private var live = false
    @AppStorage("dhlEmail") private var email = ""
    @State private var product = ""
    @State private var pakID = ""
    @State private var issue: String?
    @State private var confirmed: DHLParcel?
    @State private var reset = false
    @State private var previous = false

    private var account: DHLAccount { DHLAccount(companyID: store.companyID, live: live) }
    private var entry: BatchOrder? { store.orderBatch.orders.first { $0.id == store.selectedBatchID } }
    private var order: String { entry?.orderID ?? store.draftOrderID ?? "Einzelsendung" }
    private var marker: String { "dhl.prepared." + account.id + "." + (live ? order : "test") }

    private func makeParcel() throws -> DHLParcel {
        if !live {
            let demo = try DHLAddress(name: "Erika Muster", line: "Musterweg 1", postalCode: "53113", city: "Bonn", country: "DE")
            return DHLParcel(order: "Test", sender: demo, receiver: demo, email: "test@example.com", product: product)
        }
        let from = store.senderAddress
        let to = entry?.recipient ?? store.recipientAddress
        guard to.street2.isEmpty, to.state.isEmpty else { throw DHLError.address }
        let sender = try DHLAddress(name: from.name, line: from.street, postalCode: from.postalCode, city: from.city, country: from.country)
        let receiver = try DHLAddress(name: to.name, line: to.street1, postalCode: to.postalCode, city: to.city, country: to.country)
        return DHLParcel(order: order, sender: sender, receiver: receiver, email: email, product: product)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Label(companies.current, systemImage: "building.2")
                    Spacer()
                    Text(live ? "Echtbetrieb" : "Sandbox · Testdaten").foregroundStyle(live ? Color.orange : .secondary)
                    Button("Zugang einrichten") { store.openSettings(.dhl) }
                }
                if !live { Text("In der Sandbox werden nur fiktive Adressen verwendet. Testetiketten sind nicht für den Versand gültig.") }
                if live {
                    Picker("Bestellung", selection: $store.selectedBatchID) {
                        Text(store.draftOrderID.map { "Entwurf · #\($0)" } ?? "Aktueller Entwurf").tag(nil as UUID?)
                        ForEach(store.orderBatch.orders) { row in
                            Text("#\(row.orderID) · \(row.recipient.name)").tag(Optional(row.id))
                        }
                    }
                    TextField("E-Mail für Kaufbestätigung", text: $email)
                    Text("Der Browser kann noch bei einer anderen Firma angemeldet sein. Vor dem Bezahlen DHL-Konto und Absender prüfen.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("Paket innerhalb Deutschlands") {
                if let parcel = try? makeParcel() {
                    LabeledContent("Von", value: parcel.sender.summary)
                    LabeledContent("An", value: parcel.receiver.summary)
                } else {
                    Text("Bitte unter Einstellungen → Absender die Adresse hinterlegen und im Versand eine deutsche Hausanschrift ohne Adresszusatz auswählen.")
                    Button("Zum Versand") { store.showShippingHome() }
                }
                HStack {
                    Picker("Versandprodukt", selection: $product) {
                        Text("Bitte wählen").tag("")
                        ForEach(store.dhlCatalog.keys.sorted(), id: \.self) { id in
                            Text("\(store.dhlCatalog[id] ?? "") · \(id)").tag(id)
                        }
                    }
                    Button("Produkte laden") { run { client in
                        store.dhlCatalog = try await client.catalog()
                        product = ""
                    } }
                }
                Text("Bitte ein passendes Inlandsprodukt ohne Zusatzleistungen auswählen. Maße, Gewicht und Preis vor dem Kauf bei DHL prüfen.")
                    .font(.callout).foregroundStyle(.secondary)
                purchase
            }
            Section("Bereits bezahlte Versandmarke") {
                HStack {
                    Button("DHL-PDF öffnen …") { openPDF() }
                    if live {
                        TextField("PAKID von DHL", text: $pakID)
                        Button("PDF abrufen") {
                            let id = pakID
                            run { client in
                                let pdf = try await client.label(pakID: id)
                                try store.previewDHLData(pdf, title: "DHL-Paket.pdf")
                            }
                        }.disabled(pakID.isEmpty)
                    }
                }
                Text("Nach der Zahlung das PDF von DHL öffnen oder im Echtbetrieb mit der PAKID abrufen. Vor dem Druck die Empfängeradresse vergleichen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if store.dhlBusy { ProgressView("DHL-Anfrage läuft …") }
            if let issue { Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).textSelection(.enabled) }
        }
        .formStyle(.grouped).navigationTitle("DHL-Paket")
        .disabled(store.dhlBusy || store.shippingBusy)
        .onChange(of: marker, initial: true) { _, value in
            previous = store.defaults.bool(forKey: value)
            pakID = ""
            issue = nil
        }
        .alert("Warenkorb erneut vorbereiten?", isPresented: $reset) {
            Button("Abbrechen", role: .cancel) {}
            Button("Neuen Warenkorb erlauben") {
                store.defaults.removeObject(forKey: marker)
                store.dhlLinks[marker] = nil
                previous = false
            }
        } message: { Text("Prüfe zuerst deine DHL-Bestätigung. Ein früherer Kauf bleibt gültig.") }
    }

    @ViewBuilder private var purchase: some View {
        if previous {
            Label("Warenkorb bereits angefragt. Kaufstatus bei DHL prüfen.", systemImage: "cart")
            HStack {
                if let link = store.dhlLinks[marker] { Link("Warenkorb öffnen", destination: link) }
                Button("Erneut vorbereiten …") { reset = true }
            }
        } else if live && (entry?.submitted == true || store.printedOrderIDs.contains(order)) {
            Text("Bereits bearbeitet. Bitte den Label-Verlauf prüfen.")
        } else {
            Button(live ? "DHL-Warenkorb vorbereiten …" : "Testwarenkorb vorbereiten …") {
                do {
                    let parcel = try makeParcel()
                    _ = try parcel.body()
                    confirmed = parcel
                } catch { issue = error.localizedDescription }
            }
            .buttonStyle(.borderedProminent)
            .disabled(product.isEmpty || store.dhlCatalog[product] == nil || (try? makeParcel()) == nil)
            .confirmationDialog("Sendungsdaten an DHL übermitteln?", isPresented: Binding(
                get: { confirmed != nil }, set: { if !$0 { confirmed = nil } }
            ), titleVisibility: .visible, presenting: confirmed) { parcel in
                Button("Daten übermitteln und DHL öffnen") {
                    guard parcel == (try? makeParcel()) else { return }
                    let token = marker
                    let row = live ? entry?.id : nil
                    run { client in
                        if let row {
                            store.orderBatch.select([row], included: false)
                            guard store.orderBatch.orders.first(where: { $0.id == row })?.excluded == true else {
                                throw CocoaError(.fileWriteUnknown)
                            }
                        }
                        store.defaults.set(true, forKey: token)
                        previous = true
                        let url = try await client.prepare(parcel)
                        store.dhlLinks[token] = url
                        NSWorkspace.shared.open(url)
                    }
                }
            } message: { parcel in
                Text("\(companies.current) · \(parcel.order) · \(parcel.product)\n\(parcel.sender.summary)\n→ \(parcel.receiver.summary)\n\(parcel.email)\nDie Zahlung bestätigst du erst bei DHL. Im Echtbetrieb wird die Bestellung aus dem Brief-Sammeldruck abgewählt.")
            }
        }
    }

    private func run(_ action: @escaping @MainActor (DHLClient) async throws -> Void) {
        guard !store.dhlBusy else { return }
        let credentials = account
        store.dhlBusy = true
        issue = nil
        Task { @MainActor in
            defer { store.dhlBusy = false; store.presentNextImport() }
            do { try await action(DHLClient(live: credentials.live, key: credentials.read())) }
            catch { issue = error.localizedDescription }
        }
    }

    private func openPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.previewDHLData(Data(contentsOf: url), title: url.lastPathComponent) }
        catch { issue = error.localizedDescription }
    }
}
