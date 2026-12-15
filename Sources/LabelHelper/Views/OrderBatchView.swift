import LabelCore
import SwiftUI

struct OrderBatchView: View {
    @ObservedObject var appStore: AppStore
    @ObservedObject var batch: OrderBatchStore
    @ObservedObject var postage: PostageStampStore
    @ObservedObject var bluetooth: BluetoothPrinterService
    let openHistory: () -> Void
    @State private var search = ""
    @AppStorage("batchWithPostage") private var withPostage = true
    @AppStorage("batchPostageAmount") private var chosenAmount = ""

    var body: some View {
        let printed = appStore.printedOrderIDs
        let pending = appStore.selectedBatchOrders(excluding: printed)
        let visible = search.isEmpty ? batch.orders : batch.orders.filter {
            $0.recipient.singleLine.localizedStandardContains(search) || $0.orderID.localizedStandardContains(search)
        }
        let stamps = Dictionary(grouping: postage.entries.lazy.filter { $0.status == .available }.map(\.stamp), by: \.amount)
        let amounts = stamps.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let preferred = postage.entries.first { $0.id == appStore.selectedLetterPostageID && $0.status == .available }
        let amount = stamps[chosenAmount] != nil ? chosenAmount : preferred?.stamp.amount ?? amounts.first ?? ""
        VStack(spacing: 0) {
            if batch.orders.isEmpty {
                ContentUnavailableView {
                    Label("Keine offenen Bestellungen", systemImage: "tray")
                } description: {
                    Text("Markiere Bestellungen bei Etsy und sende sie an Label Helper. Du kannst auch eine CSV öffnen oder einen einzelnen Brief vorbereiten.")
                } actions: {
                    Button("Etsy-CSV öffnen …") { appStore.requestFileImport(.etsyCSV) }
                }
            } else {
                HSplitView {
                    orderList(visible, printed: printed).frame(minWidth: 240, idealWidth: 310, maxWidth: 420)
                    if let entry = visible.first(where: { $0.id == appStore.selectedBatchID }) {
                        detail(entry, pending: pending, stamps: stamps[amount] ?? [], printed: printed).id(entry.id).frame(minWidth: 320)
                    } else {
                        ContentUnavailableView.search(text: search).frame(minWidth: 320)
                    }
                }
                .onChange(of: visible.map(\.id), initial: true) { _, ids in
                    if appStore.selectedBatchID.map(ids.contains) != true { appStore.selectedBatchID = ids.first }
                }
            }
            Divider()
            footer(pending: pending, visible: visible, amounts: amounts, amount: amount, stamps: stamps)
        }
    }

    private func orderList(_ visible: [BatchOrder], printed: Set<String>) -> some View {
        let selectable = visible.filter { !$0.submitted && !printed.contains($0.orderID) && $0.addressReady && $0.shippingKind == .letter }
        let all = selectable.allSatisfy { $0.excluded != true }
        return VStack(spacing: 6) {
            TextField("Name oder Bestellnummer", text: $search)
                .textFieldStyle(.roundedBorder).padding(.horizontal, 12).padding(.top, 12)
            HStack {
                Text(visible.count == 1 ? "1 Bestellung" : "\(visible.count) Bestellungen").foregroundStyle(.secondary)
                Spacer()
                Button(all ? "Abwählen" : "Alle auswählen") {
                    batch.select(Set(selectable.map(\.id)), included: !all)
                }.buttonStyle(.link).disabled(selectable.isEmpty || batch.running)
            }.font(.callout).padding(.horizontal, 14)
            List(visible, selection: $appStore.selectedBatchID) { entry in
                let duplicate = printed.contains(entry.orderID)
                let locked = entry.submitted || duplicate || !entry.addressReady
                HStack(spacing: 10) {
                    Toggle("Drucken", isOn: Binding(
                        get: { !locked && entry.shippingKind == .letter && entry.excluded != true },
                        set: { batch.select([entry.id], included: $0) }
                    )).toggleStyle(.checkbox).labelsHidden()
                        .accessibilityLabel("Bestellung \(entry.orderID) drucken")
                        .disabled(locked || entry.shippingKind != .letter || batch.running)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.recipient.name.isEmpty ? "Name fehlt" : entry.recipient.name)
                            .font(.headline).lineLimit(1)
                        Text("#\(entry.orderID) · \(entry.recipient.city)").foregroundStyle(.secondary).lineLimit(1)
                        if !locked {
                            Text(entry.shippingKind == .undecided ? "Versandart wählen" : entry.shippingKind.title)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if locked {
                            Label(duplicate ? "Bereits gedruckt" : entry.submitted ? "Im Verlauf prüfen" : "Adresse ergänzen",
                                  systemImage: "exclamationmark.circle").font(.callout)
                        }
                    }
                    Spacer()
                }.padding(.vertical, 6).tag(entry.id)
            }.listStyle(.inset)
        }
    }

    private func detail(_ entry: BatchOrder, pending: [BatchOrder], stamps: [PostageStamp], printed: Set<String>) -> some View {
        let index = pending.firstIndex { $0.id == entry.id }
        let stamp = index.flatMap { stamps.indices.contains($0) ? stamps[$0] : nil }
        let settings = appStore.letterSettings(recipient: entry.recipient, note: entry.packingNote,
            needsStamp: withPostage && stamp != nil, stamp: withPostage ? stamp : nil)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Etsy #\(entry.orderID)").font(.title3.weight(.semibold))
                        Spacer()
                        if !entry.packingNote.isEmpty {
                            Button("Produktetiketten", systemImage: "tag") {
                                withAnimation { proxy.scrollTo("product-labels", anchor: .top) }
                            }.buttonStyle(.link)
                        }
                        Button("Entfernen", role: .destructive) { batch.remove(entry.id) }
                            .disabled(batch.running)
                    }
                    if entry.submitted || printed.contains(entry.orderID) {
                        Button("Druck im Verlauf prüfen …", action: openHistory)
                    } else {
                        Picker("Versandart", selection: Binding(
                            get: { entry.shippingKind },
                            set: { kind in batch.edit(entry.id) { $0.shippingOverride = kind } }
                        )) {
                            ForEach(ShippingKind.allCases, id: \.self) { Text($0.title).tag($0) }
                        }.disabled(appStore.shippingBusy)
                        if let method = entry.etsyShippingMethod {
                            Text("Etsy · " + method).font(.callout).foregroundStyle(.secondary)
                        }
                        if entry.shippingKind == .undecided {
                            Text("Wähle Brief oder Paket für diese Bestellung.").font(.callout).foregroundStyle(.secondary)
                        }
                        BatchAddressEditor(batch: batch, order: entry).disabled(batch.running)
                        if ["de", "deutschland", "germany"].contains(entry.recipient.country.lowercased()),
                           !(entry.recipient.street1 + entry.recipient.street2).contains(where: \.isNumber) {
                            Label("Keine Hausnummer erkannt. Bitte Adresse prüfen.", systemImage: "exclamationmark.triangle")
                                .font(.callout).foregroundStyle(.orange)
                        }
                        if entry.shippingKind == .letter, entry.addressReady, settings.sender.isComplete {
                            BatchPreview(settings: settings)
                            if withPostage && stamp == nil {
                                Text(index == nil ? "Abgewählt · Vorschau ohne Porto" : "Keine passende Marke verfügbar")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                        } else if !settings.sender.isComplete {
                            Button { appStore.openSettings() } label: { Label("Absender ergänzen …", systemImage: "gearshape") }
                        }
                        TextField("Packhinweis ergänzen", text: Binding(
                            get: { entry.packingNote },
                            set: { batch.updatePackingNote($0, for: entry.id) }
                        ), axis: .vertical)
                            .textFieldStyle(.roundedBorder).lineLimit(1...5).disabled(batch.running)
                        if entry.shippingKind == .letter && !settings.continuous && !entry.packingNote.isEmpty {
                            Text("Packhinweis wird nur auf Endlosrolle gedruckt.").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    if entry.shippingKind == .parcel && !entry.submitted && !printed.contains(entry.orderID) {
                        Button("DHL-Paket vorbereiten", systemImage: "shippingbox") { appStore.selection = .dhl }
                            .disabled(appStore.shippingBusy)
                    }
                    if !entry.packingNote.isEmpty {
                        ShippingProducts(store: appStore, bluetooth: bluetooth, orderID: entry.orderID,
                                         note: entry.packingNote, batchID: entry.id).id("product-labels")
                    }
                }.padding(18).frame(maxWidth: 630, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
    }

    private func footer(pending: [BatchOrder], visible: [BatchOrder], amounts: [String], amount: String,
                        stamps: [String: [PostageStamp]]) -> some View {
        let count = pending.count
        let issue = appStore.batchPrintIssue(withPostage: withPostage, amount: amount, pending: pending)
        return VStack(alignment: .leading, spacing: 8) {
            if let error = appStore.backupError {
                Label("Automatische Sicherung fehlgeschlagen · \(error)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout)
            }
            if let message = batch.storageError ?? batch.message ?? appStore.lastMessage {
                Text(message).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if batch.running {
                HStack {
                    ProgressView().controlSize(.small)
                    Spacer()
                    Button(batch.stopping ? "Hält nach diesem Brief an" : "Nach diesem Brief anhalten") { batch.stopAfterCurrent() }
                        .disabled(batch.stopping)
                }
            } else if !batch.orders.isEmpty {
                if count > 0, let issue {
                    Label(issue, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.secondary)
                }
                let selectedIDs = Set(pending.map(\.id))
                let hidden = selectedIDs.count - visible.filter { selectedIDs.contains($0.id) }.count
                let remaining = (stamps[amount]?.count ?? 0) - count
                if withPostage && count > 0 && (0...3).contains(remaining) {
                    Label("Nach diesem Druck noch \(remaining) Marken zu \(amount) €.", systemImage: "exclamationmark.circle")
                        .font(.callout).foregroundStyle(.orange)
                }
                if hidden > 0 {
                    Button("Suche löschen · \(hidden) ausgewählte Bestellungen ausgeblendet") { search = "" }.buttonStyle(.link)
                }
                if count > 0 {
                    HStack {
                        Toggle("Mit Briefmarke", isOn: $withPostage)
                        if withPostage {
                            if !amounts.isEmpty {
                                Picker("Porto", selection: Binding(get: { amount }, set: { chosenAmount = $0 })) {
                                    ForEach(amounts, id: \.self) { value in
                                        Text("\(value) € · \(stamps[value]?.count ?? 0) verfügbar").tag(value)
                                    }
                                }.labelsHidden().fixedSize()
                            } else {
                                Button("Marken importieren …") { appStore.requestFileImport(.postage) }
                            }
                        }
                        Spacer()
                        Button(count == 1 ? "1 Brief drucken" : "\(count) Briefe drucken") {
                            appStore.startOrderBatch(withPostage: withPostage, amount: amount)
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(issue != nil || appStore.shippingBusy || hidden > 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
    }
}

private struct BatchPreview: View {
    let settings: LetterReviewSettings
    @State private var plan: LetterPrintPlan?
    @State private var error: String?
    @State private var index = 0

    var body: some View {
        VStack(alignment: .leading) {
            if let plan, plan.settings == settings, !plan.pages.isEmpty {
                let page = plan.pages[min(index, plan.pages.count - 1)]
                if plan.pages.count > 1 {
                    Picker("Vorschau", selection: $index) {
                        ForEach(plan.pages.indices, id: \.self) { Text(plan.pages[$0].title).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented)
                }
                LabelPaperCanvas(image: page.image).frame(height: 220)
                Text(page.format.sizeDescription).font(.caption).foregroundStyle(.secondary)
            } else {
                LabelPaperCanvas(image: nil, placeholder: error).frame(height: 220)
            }
        }.task(id: settings) {
            index = 0
            error = nil
            do {
                try await Task.sleep(for: .milliseconds(130))
                plan = try LetterPrintPlan.make(for: settings)
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }
}

private struct BatchAddressEditor: View {
    @ObservedObject var batch: OrderBatchStore
    let order: BatchOrder
    @State private var editing = false

    var body: some View {
        DisclosureGroup(isExpanded: $editing) {
            Grid(alignment: .leading) {
                field("Name", \.name)
                field("Straße", \.street1)
                field("Zusatz", \.street2)
                field("PLZ", \.postalCode)
                field("Ort", \.city)
                field("Region", \.state)
                field("Land", \.country)
            }.textFieldStyle(.roundedBorder).padding(.vertical, 6)
        } label: {
            Text(editing ? "Adresse bearbeiten" : order.recipient.singleLine)
                .lineLimit(3).textSelection(.enabled)
        }
        .onAppear { editing = !order.addressReady }
    }

    private func field(_ label: String, _ key: KeyPath<RecipientAddress, String>) -> some View {
        GridRow {
            Text(label)
            TextField(label, text: Binding(get: { order.recipient[keyPath: key] }, set: { text in
                batch.edit(order.id) { item in
                    let current = item.recipient
                    func value(_ path: KeyPath<RecipientAddress, String>) -> String {
                        key == path ? text : current[keyPath: path]
                    }
                    item.recipient = RecipientAddress(name: value(\.name), street1: value(\.street1),
                        street2: value(\.street2), postalCode: value(\.postalCode), city: value(\.city),
                        state: value(\.state), country: value(\.country))
                }
            })).labelsHidden()
        }
    }
}
