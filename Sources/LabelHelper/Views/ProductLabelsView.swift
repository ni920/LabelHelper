import AppKit
import LabelCore
import SwiftUI

struct ProductLabelsView: View {
    @ObservedObject var appStore: AppStore
    @ObservedObject var bluetooth: BluetoothPrinterService
    @AppStorage("productLabelManufacturer") private var manufacturerOverride = ""
    private var manufacturer: String {
        manufacturerOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? appStore.senderName : manufacturerOverride
    }
    @AppStorage("productLabelAddress") private var addressOverride = ""
    private var address: String {
        guard addressOverride.isEmpty, manufacturerOverride.isEmpty, appStore.senderAddress.isComplete else { return addressOverride }
        return [appStore.senderStreet, appStore.senderPostalCode + " " + appStore.senderCity, appStore.senderCountry].joined(separator: ", ")
    }
    @AppStorage("productLabelEmail") private var email = ""
    @State private var name = ""
    @State private var kind = ""
    @State private var typeCode = ""
    @AppStorage("productLabelIncludeContact") private var includeContact = false
    @State private var corrections: [Int: ProductLabelBatch.Correction] = [:]
    @State private var correctionQuantity = 1
    @State private var batchError: String?
    @State private var confirmReprint = false
    @State private var selectedLine: Int?
    @AppStorage("productLabelFormat") private var selectedFormat = LabelFormat.address70x36.id
    private var rules: ProductLabelRules {
        ProductLabelRules(defaults: appStore.defaults, profileName: appStore.productProfile?.name)
    }
    private var suggestedCode: String? { appStore.productRules.code(name: name, kind: kind, profile: appStore.productProfile) }
    @State private var remembered: Set<Int> = []
    private struct PreviewInput: Equatable {
        let draft: ProductLabelDraft
        let format: LabelFormat
        let feed: Double
    }
    private var previewInput: PreviewInput {
        PreviewInput(draft: draft, format: format, feed: appStore.continuousExtraFeedMM)
    }
    @State private var renderedInput: PreviewInput?
    @State private var renderedRaster: LabelRaster?
    private var raster: LabelRaster? { renderedInput == previewInput ? renderedRaster : nil }
    @State private var image: NSImage?
    @State private var previewError: String?
    @State private var printMessage: String?
    @State private var printFailed = false

    private static let formats: [LabelFormat] = [
        .init(id: "product-50x30", name: "Kompakt", widthMM: 50, heightMM: 30),
        .address70x36, .address89x36, .square50, .product100x50
    ]

    private var draft: ProductLabelDraft {
        .init(name: name, kind: kind, typeCode: typeCode, manufacturer: manufacturer,
              includeContact: includeContact, address: address, email: email)
    }

    private var format: LabelFormat {
        if appStore.labelStockMode == .continuous100 { return .continuous(heightMM: includeContact ? 50 : 36) }
        return Self.formats.first { $0.id == selectedFormat } ?? .address70x36
    }

    private var title: String { appStore.canPrintSelectedMaterialOverBluetooth ? "Jetzt drucken" : "Über USB drucken" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let profile = appStore.productProfile {
                    Label("Produktprofil · \(profile.name)", systemImage: "tag").foregroundStyle(.secondary)
                } else if let issue = appStore.productProfileError {
                    Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if !appStore.orderBatch.orders.isEmpty {
                    Picker("Bestellung", selection: $appStore.selectedBatchID) {
                        if let draftID = appStore.draftOrderID {
                            Text("Entwurf · #\(draftID)").tag(nil as UUID?)
                        } else {
                            Text("Manuelles Etikett").tag(nil as UUID?)
                        }
                        ForEach(appStore.orderBatch.orders) { entry in
                            Text("#\(entry.orderID) · \(entry.recipient.name)").tag(Optional(entry.id))
                        }
                    }
                    .disabled(appStore.shippingBusy)
                }
                if appStore.productLabelOrder == nil {
                    Text("Übernimm eine Bestellung aus Etsy oder öffne eine Artikel-CSV. Name, Variante, Typcode und Menge werden für bekannte Artikel automatisch ausgefüllt.")
                        .foregroundStyle(.secondary)
                }
                if let order = appStore.productLabelOrder { orderControls(order) }
                form.disabled(appStore.shippingBusy)
                if ((appStore.productLabelOrder?.lines.isEmpty ?? true) ||
                    appStore.productLabelOrder?.orderID.range(of: "^[0-9]{4,}$", options: .regularExpression) == nil),
                   let raster {
                    LabeledContent("Druckformat", value: appStore.printedLabelFormat(format).sizeDescription)
                    if appStore.canPrintSelectedMaterialOverBluetooth, !bluetooth.connectionState.isReady {
                        PrinterConnectionView(appStore: appStore, bluetooth: bluetooth)
                    }
                    Button(title, systemImage: "printer") { printLabel(raster) }
                        .buttonStyle(.borderedProminent)
                        .disabled(appStore.shippingBusy || (appStore.canPrintSelectedMaterialOverBluetooth && !bluetooth.connectionState.isReady))
                }
                if let printMessage {
                    Label(printMessage, systemImage: printFailed ? "exclamationmark.triangle" : "checkmark.circle")
                        .foregroundStyle(printFailed ? Color.red : Color.secondary)
                }
                LabelPaperCanvas(image: raster == nil ? nil : image, placeholder: previewError ?? "Produktname, Typcode und Hersteller eintragen.")
                    .frame(minHeight: 230, idealHeight: 280)
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Produktetiketten")
        .task(id: previewInput) {
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            render()
        }
        .onChange(of: appStore.productLabelOrder, initial: true) { _, order in
            let saved = order.map { rules.corrections(for: $0) } ?? [:]
            corrections = saved
            remembered = Set(saved.keys)
            batchError = nil
            confirmReprint = false
            let lines = order?.lines ?? []
            select(lines.first { $0.product == nil && saved[$0.id] == nil } ?? lines.first)
        }
        .confirmationDialog("Ganze Bestellung erneut drucken?", isPresented: $confirmReprint, titleVisibility: .visible) {
            Button("Erneuten Druck freigeben", role: .destructive) {
                if let order = appStore.productLabelOrder { appStore.allowProductBatchReprint(order.orderID) }
            }
        } message: {
            Text("Prüfe zuerst die bereits ausgegebenen Etiketten. Nach der Freigabe kannst du die ganze Bestellung erneut drucken.")
        }
    }

    private func orderControls(_ order: ProductLabelOrder) -> some View {
        let lines = order.lines
        let selected = lines.first { $0.id == selectedLine }
        return GroupBox("Etsy-Bestellung #\(order.orderID)") {
            VStack(alignment: .leading, spacing: 8) {
                if lines.isEmpty {
                    Text("Keine Artikeldaten verfügbar. Öffne die Bestelldetails in Etsy und übernimm sie erneut oder fülle das Etikett manuell aus.")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Bestellposition", selection: Binding(
                        get: { selectedLine },
                        set: { id in select(lines.first { $0.id == id }) }
                    )) {
                        Text("Position wählen oder manuell ausfüllen").tag(nil as Int?)
                        ForEach(lines) { line in
                            Text(line.title).tag(Optional(line.id))
                        }
                    }
                    .disabled(appStore.shippingBusy)
                    if let selected {
                        if let quantity = selected.quantity {
                            Text("Bestellt: \(quantity) Stück").foregroundStyle(.secondary)
                        }
                        if needsCorrection(selected) {
                            if selected.product == nil && corrections[selected.id] == nil {
                                Label("Bitte Angaben unten prüfen und übernehmen.", systemImage: "exclamationmark.triangle")
                                    .foregroundStyle(.secondary)
                            }
                            HStack {
                                if selected.quantity == nil {
                                    Stepper("Stückzahl: \(correctionQuantity)", value: $correctionQuantity, in: 1...100)
                                }
                                Button("Übernehmen") { apply(selected, in: order, remember: false) }
                                    .disabled(raster == nil || appStore.shippingBusy)
                                if selected.quantity != nil {
                                    Button("Übernehmen & merken") { apply(selected, in: order, remember: true) }
                                        .help("Für denselben Artikeltitel mit denselben Varianten auf diesem Mac speichern")
                                        .disabled(raster == nil || appStore.shippingBusy)
                                }
                            }
                        } else if corrections[selected.id] == nil {
                            Label("Automatisch zugeordnet", systemImage: "checkmark.circle")
                                .foregroundStyle(.secondary)
                        }
                        if remembered.contains(selected.id) {
                            HStack {
                                Label("Zuordnung gespeichert", systemImage: "checkmark.circle")
                                Button("Vergessen") {
                                    rules.save(nil, for: selected)
                                    for line in lines where line.title == selected.title {
                                        remembered.remove(line.id)
                                        corrections[line.id] = nil
                                    }
                                    select(selected)
                                }.buttonStyle(.link).disabled(appStore.shippingBusy)
                            }
                        }
                    }
                    batchControls(order)
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func needsCorrection(_ line: ProductLabelOrder.Line) -> Bool {
        if let edited = corrections[line.id] {
            return edited.name != name || edited.kind != kind || edited.code != typeCode ||
                (line.quantity == nil && edited.quantity != correctionQuantity)
        }
        guard let product = line.product else { return true }
        return product.name != name || product.kind != kind || product.code != typeCode
    }

    private func apply(_ selected: ProductLabelOrder.Line, in order: ProductLabelOrder, remember: Bool) {
        if remember {
            rules.save(.init(name: name, kind: kind, code: typeCode), for: selected)
        }
        for line in order.lines where line.id == selected.id || (remember && line.title == selected.title && line.quantity != nil) {
            corrections[line.id] = .init(name: name, kind: kind, code: typeCode,
                                         quantity: line.quantity ?? correctionQuantity)
            if remember { remembered.insert(line.id) }
            else { remembered.remove(line.id) }
        }
        batchError = nil
        if let next = order.lines.first(where: { $0.product == nil && corrections[$0.id] == nil }) {
            select(next)
        }
    }

    @ViewBuilder
    private func batchControls(_ order: ProductLabelOrder) -> some View {
        let positions = ProductLabelBatch.positions(order, corrections: corrections)
        let missing = positions.filter { $0 == nil }.count
        let count = positions.compactMap { $0 }.reduce(0) { $0 + $1.quantity }
        let validOrderID = order.orderID.range(of: "^[0-9]{4,}$", options: .regularExpression) != nil
        let unappliedEdit = order.lines.first { $0.id == selectedLine }.map {
            positions[$0.id] != nil && needsCorrection($0)
        } ?? false
        if let storageError = appStore.productBatchStorageError {
            Label(storageError, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        }
        if let status = appStore.productBatchStatus[order.orderID] {
            switch status.phase {
            case .running:
                ProgressView("Druck: \(status.confirmed) von \(status.total)", value: Double(status.confirmed), total: Double(status.total))
            case .complete:
                Label("\(status.confirmed) Etiketten vom Drucker bestätigt", systemImage: "checkmark.circle")
                Button("Erneut drucken …") { confirmReprint = true }
                    .disabled(appStore.shippingBusy || appStore.productBatchStorageError != nil)
            case .needsCheck:
                Label("Angehalten: \(status.confirmed) von \(status.total) bestätigt. Bitte Ausdrucke prüfen.",
                      systemImage: "exclamationmark.triangle")
                if let issue = status.issue { Text(issue).foregroundStyle(.secondary) }
                Button("Druck erneut freigeben …") { confirmReprint = true }
                    .disabled(appStore.shippingBusy || appStore.productBatchStorageError != nil)
            }
        } else {
            if !validOrderID {
                Text("Ohne Etsy-Bestellnummer ist nur Einzeldruck möglich.").foregroundStyle(.secondary)
            }
            if unappliedEdit {
                Text("Bitte die bearbeitete Position übernehmen, bevor du druckst.").foregroundStyle(.secondary)
            }
            if count > 0 {
                DisclosureGroup("Druckliste · \(positions.count - missing) von \(positions.count) Positionen zugeordnet") {
                    ForEach(Array(positions.enumerated()), id: \.offset) { row in
                        if let item = row.element {
                            Text(["\(item.quantity) × \(item.name)", item.kind, item.code].filter { !$0.isEmpty }.joined(separator: " · "))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            if missing > 0 {
                Text("\(missing) Position(en) noch offen. Erst prüfen, dann alle Etiketten zusammen drucken.")
                    .foregroundStyle(.secondary)
            }
            if count > ProductLabelBatch.maximumLabels {
                Text("Maximal \(ProductLabelBatch.maximumLabels) Etiketten pro Bestellung im Ein-Klick-Druck.")
                    .foregroundStyle(.secondary)
            }
            if manufacturer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Hersteller einmal unten eintragen. Das Profil bleibt gespeichert.").foregroundStyle(.secondary)
            }
            if !appStore.canPrintSelectedMaterialOverBluetooth {
                Text("Der Ein-Klick-Druck braucht Bluetooth mit passender Firmware. Einzelne Etiketten sind weiter per USB möglich.")
                    .foregroundStyle(.secondary)
                if let raster {
                    Button("Nur dieses Etikett über USB drucken") { printLabel(raster) }.disabled(appStore.shippingBusy)
                }
            } else if !bluetooth.connectionState.isReady {
                PrinterConnectionView(appStore: appStore, bluetooth: bluetooth)
            }
            Button(count == 1 ? "1 Etikett drucken" : "\(count) Etiketten drucken", systemImage: "printer") { startBatch(order) }
                .buttonStyle(.borderedProminent)
                .disabled(!validOrderID || unappliedEdit || appStore.productBatchStorageError != nil || missing > 0 || count == 0 || count > ProductLabelBatch.maximumLabels ||
                          manufacturer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          appStore.shippingBusy || !appStore.canPrintSelectedMaterialOverBluetooth ||
                          !bluetooth.connectionState.isReady)
            if let batchError { Label(batchError, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
        }
    }

    private func startBatch(_ order: ProductLabelOrder) {
        batchError = nil
        do {
            let jobs = try ProductLabelBatch.make(order: order, corrections: corrections, profile: draft, render: printableRaster)
            appStore.printProductBatch(jobs, orderID: order.orderID)
        } catch { batchError = error.localizedDescription }
    }

    private func printableRaster(_ draft: ProductLabelDraft) throws -> LabelRaster {
        let pdf = try ProductLabelWriter.makePDF(draft, format: format)
        let rendered = try LabelRenderer.render(pdfData: pdf, format: format)
        return appStore.applyingMaterialCutGuide(to: rendered)
    }

    private func select(_ line: ProductLabelOrder.Line?) {
        selectedLine = line?.id
        let correction = line.flatMap { corrections[$0.id] }
        correctionQuantity = correction?.quantity ?? 1
        let fields = line?.title.components(separatedBy: " · ") ?? []
        let title = fields.first ?? ""
        name = correction?.name ?? line?.product?.name ?? appStore.productRules.extract(title) ?? title
        kind = correction?.kind ?? line?.product?.kind ?? fields.dropFirst().joined(separator: " · ")
        typeCode = correction?.code ?? line?.product?.code ?? suggestedCode ?? ""
    }

    private func editProduct(name newName: String, kind newKind: String) {
        let automatic = typeCode.isEmpty || typeCode == suggestedCode
        name = newName
        kind = newKind
        if automatic { typeCode = suggestedCode ?? "" }
    }

    private var form: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
                Text("Produktname")
                TextField("Produktname", text: Binding(get: { name }, set: { editProduct(name: $0, kind: kind) }))
            }
            GridRow {
                Text("Variante")
                HStack {
                    TextField("Optional", text: Binding(get: { kind }, set: { editProduct(name: name, kind: $0) }))
                        .accessibilityLabel("Variante")
                    if let profile = appStore.productProfile, !profile.variants.isEmpty {
                        Menu("Aus Profil") {
                            ForEach(profile.variants, id: \.code) { item in
                                Button(item.name) { editProduct(name: name, kind: item.name) }
                            }
                        }.fixedSize()
                    }
                }
            }
            GridRow {
                Text("Typcode")
                HStack {
                    TextField("z. B. ART-01", text: $typeCode).accessibilityLabel("Typcode")
                    Button("Vorschlagen") { if let code = suggestedCode { typeCode = code } }
                        .disabled(suggestedCode == nil)
                }
            }
            GridRow {
                Text("Hersteller")
                HStack {
                    TextField(appStore.senderName.isEmpty ? "Name oder Firmenname" : appStore.senderName, text: $manufacturerOverride)
                        .accessibilityLabel("Abweichender Hersteller")
                    if manufacturerOverride.isEmpty {
                        Text("Wie Absender").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("Absender verwenden") { manufacturerOverride = ""; addressOverride = "" }
                    }
                }
            }
            GridRow {
                Color.clear.frame(width: 0, height: 0)
                Toggle("Postanschrift und E-Mail mitdrucken", isOn: $includeContact)
            }
            if includeContact {
                GridRow {
                    Text("Postanschrift")
                    TextField(address.isEmpty ? "Straße, PLZ, Ort, Land" : address, text: $addressOverride, axis: .vertical)
                        .lineLimit(1...3).accessibilityLabel("Postanschrift")
                }
                GridRow {
                    Text("E-Mail")
                    TextField("E-Mail-Adresse", text: $email).accessibilityLabel("E-Mail")
                }
            }
            if appStore.labelStockMode != .continuous100 {
                GridRow {
                    Text("Format")
                    Picker("Etikettenformat", selection: $selectedFormat) {
                        ForEach(Self.formats) { Text($0.sizeDescription).tag($0.id) }
                    }.labelsHidden()
                }
            }
        }
    }

    private func render() {
        printMessage = nil
        previewError = nil
        image = nil
        renderedInput = previewInput
        renderedRaster = nil
        do {
            let printable = try printableRaster(draft)
            guard let preview = LabelPreviewRenderer.image(from: printable) else {
                throw LabelRendererError.cannotCreateBitmap
            }
            image = preview
            renderedRaster = printable
        } catch { previewError = error.localizedDescription }
    }

    private func printLabel(_ raster: LabelRaster) {
        printMessage = nil
        printFailed = false
        appStore.printProductLabel(raster, format: appStore.printedLabelFormat(format)) { result in
            switch result {
            case .success: printMessage = "Produktetikett an den Drucker übergeben."
            case .failure(let error):
                printMessage = error.localizedDescription
                printFailed = true
            }
        }
    }
}
