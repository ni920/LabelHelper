import LabelCore
import SwiftUI

struct ShippingProducts: View {
    @ObservedObject var store: AppStore
    @ObservedObject var bluetooth: BluetoothPrinterService
    let orderID: String
    let note: String
    let batchID: UUID?
    private var prefs = ProductPreferences()
    @State private var resolved: Resolution?
    @State private var error: String?
    @State private var index = 0

    private struct Input: Equatable {
        let id: String
        let note: String
        let profile: ProductLabelDraft
        let format: LabelFormat
        let feed: Double
    }

    private struct Resolution {
        let input: Input
        let order: ProductLabelOrder
        let corrections: [Int: ProductLabelBatch.Correction]
        let positions: [ProductLabelBatch.Correction?]
        var count: Int { positions.compactMap { $0 }.reduce(0) { $0 + $1.quantity } }
    }

    private var input: Input {
        Input(id: orderID, note: note, profile: prefs.draft(store), format: prefs.format(store), feed: store.continuousExtraFeedMM)
    }

    init(store: AppStore, bluetooth: BluetoothPrinterService, orderID: String, note: String, batchID: UUID?) {
        self.store = store
        self.bluetooth = bluetooth
        self.orderID = orderID
        self.note = note
        self.batchID = batchID
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 7) {
                if let resolved, resolved.input == input {
                    content(resolved)
                } else {
                    Text("Artikel werden geprüft …").foregroundStyle(.secondary)
                }
                Button("Produktetiketten bearbeiten") {
                    store.selectedBatchID = batchID
                    store.selection = .products
                }.disabled(store.shippingBusy)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
        } label: { Label("Produktetiketten", systemImage: "tag") }
        .task(id: input) {
            let current = input
            error = nil
            index = 0
            do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
            let order = store.productOrder(id: current.id, note: current.note)
            let rules = ProductLabelRules(defaults: store.defaults, profileName: store.productProfile?.name)
            let corrections = rules.corrections(for: order)
            index = order.lines.first { $0.product != nil || corrections[$0.id] != nil }?.id ?? 0
            resolved = Resolution(input: current, order: order, corrections: corrections,
                                  positions: ProductLabelBatch.positions(order, corrections: corrections))
        }
    }

    @ViewBuilder private func content(_ result: Resolution) -> some View {
        let maker = result.input.profile.manufacturer
        let missing = result.positions.filter { $0 == nil }.count
        let count = result.count
        Text((maker.isEmpty ? "Hersteller fehlt" : maker) + " · " + store.printedLabelFormat(result.input.format).sizeDescription)
            .font(.callout).foregroundStyle(.secondary)
        if result.positions.isEmpty {
            Text("Keine Artikel in der Bestellung.").foregroundStyle(.secondary)
        } else {
            ForEach(result.order.lines) { line in
                if let item = result.positions[line.id] {
                    Button {
                        index = line.id
                    } label: {
                        HStack {
                            Image(systemName: index == line.id ? "eye.fill" : "eye")
                            Text("\(item.quantity) × " + [item.name, item.kind, item.code].filter { !$0.isEmpty }.joined(separator: " · "))
                                .multilineTextAlignment(.leading)
                        }
                    }.buttonStyle(.plain).foregroundStyle(index == line.id ? Color.accentColor : Color.primary)
                } else {
                    Label(line.title + " · bitte zuordnen", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            if result.positions.indices.contains(index), let position = result.positions[index] {
                ShippingProductPreview(store: store, draft: result.input.profile, item: position, format: result.input.format)
                    .id(index)
            }
            if let status = store.productBatchStatus[orderID] {
                Text(status.issue ?? (status.phase == .needsCheck ? "Druck prüfen" : "\(status.confirmed) von \(status.total) gedruckt"))
            } else if let problem = store.productBatchStorageError ?? error {
                Text(problem).foregroundStyle(.red)
            } else if missing == 0 {
                if count > ProductLabelBatch.maximumLabels {
                    Text(ProductLabelBatch.PlanError.tooMany.localizedDescription)
                } else {
                    Button(count == 1 ? "1 Produktetikett drucken" : "\(count) Produktetiketten drucken", systemImage: "printer") {
                        printBatch(result)
                    }.disabled(store.shippingBusy || (store.canPrintSelectedMaterialOverBluetooth && !bluetooth.connectionState.isReady) || maker.isEmpty ||
                               orderID.range(of: "^[0-9]{4,}$", options: .regularExpression) == nil)
                    if !store.canPrintSelectedMaterialOverBluetooth {
                        Text("USB · Im Druckdialog eine Kopie für alle Seiten wählen.").font(.callout).foregroundStyle(.secondary)
                    } else if !bluetooth.connectionState.isReady {
                        Text("Bluetooth-Drucker verbinden.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func printBatch(_ result: Resolution) {
        guard result.input == input else { return }
        do {
            let jobs = try ProductLabelBatch.make(order: result.order, corrections: result.corrections,
                                                  profile: result.input.profile) {
                try store.productRaster($0, format: result.input.format)
            }
            store.printProductBatch(jobs, orderID: orderID, format: result.input.format)
        } catch { self.error = error.localizedDescription }
    }
}

private struct ShippingProductPreview: View {
    let store: AppStore
    let draft: ProductLabelDraft
    let item: ProductLabelBatch.Correction
    let format: LabelFormat
    @State private var image: NSImage?
    @State private var problem = ""

    var body: some View {
        LabelPaperCanvas(image: image, placeholder: problem)
            .frame(height: 156)
            .task {
                var label = draft
                label.name = item.name
                label.kind = item.kind
                label.typeCode = item.code
                do { image = LabelPreviewRenderer.image(from: try store.productRaster(label, format: format)) }
                catch { problem = error.localizedDescription }
            }
    }
}
