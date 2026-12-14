import AppKit
import LabelCore
import SwiftUI

struct ProductLabelsView: View {
    @ObservedObject var appStore: AppStore
    @ObservedObject var bluetooth: BluetoothPrinterService
    @AppStorage("productLabelManufacturer") private var manufacturer = ""
    @AppStorage("productLabelAddress") private var address = ""
    @AppStorage("productLabelEmail") private var email = ""
    @State private var name = ""
    @State private var kind = ProductLabelDraft.Kind.figure
    @State private var typeCode = ""
    @State private var includeContact = false
    @State private var selectedLine: Int?
    @State private var selectedFormat = LabelFormat.address70x36.id
    @State private var raster: LabelRaster?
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
                Text("Produktetiketten").font(.largeTitle.bold())
                Text("Typcode für Produkt, Produktbeutel oder Karton. Ohne Versandlabel und ohne Porto.")
                    .foregroundStyle(.secondary)
                if let order = appStore.productLabelOrder { orderControls(order) }
                form
                if let raster {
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
                LabelPaperCanvas(image: image, placeholder: previewError ?? "Produktname, Typcode und Hersteller eintragen.")
                    .frame(minHeight: 230, idealHeight: 280)
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: draft, initial: true) { _, _ in render() }
        .onChange(of: appStore.productLabelOrder, initial: true) { _, order in
            let lines = order?.lines ?? []
            select(lines.count == 1 && lines[0].product != nil ? lines[0] : nil)
        }
        .onChange(of: appStore.productLabelReviewSequence) { _, _ in
            let lines = appStore.productLabelOrder?.lines ?? []
            select(lines.count == 1 && lines[0].product != nil ? lines[0] : nil)
        }
        .onChange(of: format) { _, _ in render() }
        .onChange(of: appStore.continuousExtraFeedMM) { _, _ in render() }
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
                    if let selected {
                        if let quantity = selected.quantity {
                            Text("Bestellt: \(quantity) Stück · Druck bleibt manuell.")
                                .foregroundStyle(.secondary)
                        }
                        if selected.product == nil {
                            Label("Produkt oder Variante nicht eindeutig. Bitte mit der Etsy-Position abgleichen und von Hand eintragen.",
                                  systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Wähle die Position, für die du das Etikett brauchst.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func select(_ line: ProductLabelOrder.Line?) {
        selectedLine = line?.id
        name = line?.product?.name ?? ""
        kind = line?.product?.kind ?? .figure
        typeCode = line?.product?.code ?? ""
    }

    private var productNameBinding: Binding<String> {
        Binding(get: { name }, set: { newName in
            if name != newName { typeCode = "" }
            name = newName
        })
    }

    private var productKindBinding: Binding<ProductLabelDraft.Kind> {
        Binding(get: { kind }, set: { newKind in
            if kind != newKind { typeCode = "" }
            kind = newKind
        })
    }

    private var form: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
                Text("Produktname")
                TextField("z. B. Bruno", text: productNameBinding).accessibilityLabel("Produktname")
            }
            GridRow {
                Text("Variante")
                Picker("Variante", selection: productKindBinding) {
                    ForEach(ProductLabelDraft.Kind.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            GridRow {
                Text("Typcode")
                HStack {
                    TextField("z. B. WB-BRU-FIG", text: $typeCode).accessibilityLabel("Typcode")
                    Button("Vorschlagen") { if let code = draft.suggestedCode { typeCode = code } }
                        .disabled(draft.suggestedCode == nil)
                }
            }
            GridRow {
                Text("Hersteller")
                TextField("Name oder Firmenname", text: $manufacturer).accessibilityLabel("Hersteller")
            }
            GridRow {
                Color.clear.frame(width: 0, height: 0)
                Toggle("Postanschrift und E-Mail mitdrucken", isOn: $includeContact)
            }
            if includeContact {
                GridRow {
                    Text("Postanschrift")
                    TextField("Straße, PLZ, Ort, Land", text: $address, axis: .vertical)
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
        raster = nil
        do {
            let pdf = try ProductLabelWriter.makePDF(draft, format: format)
            let rendered = try LabelRenderer.render(pdfData: pdf, format: format)
            let printable = appStore.applyingMaterialCutGuide(to: rendered)
            guard let preview = LabelPreviewRenderer.image(from: printable) else {
                throw LabelRendererError.cannotCreateBitmap
            }
            image = preview
            raster = printable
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
