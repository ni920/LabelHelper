import SwiftUI
import LabelCore

struct ProductDesigner: View {
    @ObservedObject var store: AppStore
    @AppStorage("productNamePattern") private var pattern = ""
    @AppStorage("typeCodePattern") private var template = ""
    @AppStorage("autoProductRules") private var automatic = false
    private var prefs = ProductPreferences()
    @State private var example = "Keramik Tasse"
    @State private var variant = "Blau"
    @State private var image: NSImage?
    @State private var boxes: [ProductLayout.Field: CGRect] = [:]
    @State private var selection = ProductLayout.Field.name
    @State private var message = ""
    @State private var warning = ""
    @GestureState private var drag: CGSize = .zero

    private var format: LabelFormat { prefs.format(store) }
    private var layout: ProductLayout { prefs.draft(store).layout }
    private var place: ProductLayout.Placement { layout[selection] }
    private var top: Double { place.y ?? boxes[selection]?.minY ?? 2.5 }
    private struct Sample: Equatable {
        var title, kind, pattern, template: String
        var format: LabelFormat
        var profile: ProductLabelDraft
    }
    private var sample: Sample {
        Sample(title: example, kind: variant, pattern: pattern, template: template, format: format, profile: prefs.draft(store))
    }

    init(store: AppStore) {
        self.store = store
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Feld anklicken oder verschieben").foregroundStyle(.secondary)
                Spacer()
                if store.labelStockMode == .continuous100 {
                    Text("Endlosrolle · " + format.sizeDescription)
                } else {
                    Picker("Format", selection: prefs.$selectedFormat) {
                        ForEach(ProductPreferences.formats) { Text($0.sizeDescription).tag($0.id) }
                    }.fixedSize()
                }
            }.padding(.horizontal, 12)
            canvas.frame(height: 210)
            if !warning.isEmpty {
                Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
            Form {
                Section {
                    Picker("Feld", selection: $selection) {
                        ForEach(ProductLayout.Field.allCases.filter { boxes[$0] != nil || $0 == selection }) { field in
                            Text(field.title).tag(field)
                        }
                    }
                    HStack(spacing: 16) {
                        adjustment("Links", value: place.x, range: 1.5...(format.widthMM - 2), unit: "mm") { $0.x = $1 }
                        adjustment("Oben", value: top, range: 1.5...(format.heightMM - 2), unit: "mm") { $0.y = $1 }
                        adjustment("Schrift", value: place.size, range: 7...24, unit: "pt") { $0.size = $1 }
                    }.monospacedDigit()
                    HStack {
                        Button("Automatische Höhe") { edit { $0.y = nil } }.disabled(place.y == nil)
                        Button("Feld zurücksetzen") { edit { $0 = ProductLayout()[selection] } }
                        Spacer()
                        Button("Layout zurücksetzen") { save(ProductLayout(), validating: false) }
                    }
                }
                Section("Beispiel für die Vorschau") {
                    TextField("Artikeltitel", text: $example)
                    TextField("Variante", text: $variant)
                }
                Section("Vorschläge für neue Artikel") {
                    TextField("Produktname per Regex", text: $pattern, prompt: Text(#"Keramik (\w+)"#))
                    Text("Die erste Gruppe oder der gesamte Treffer wird zum Namen. Leer lassen für den Originaltitel.")
                        .font(.callout).foregroundStyle(.secondary)
                    TextField("Typcode", text: $template, prompt: Text("ART-{NAME:3}-{VARIANTE:2}"))
                    Text("Verwende {NAME} und optional {VARIANTE}. Eine Zahl begrenzt die Länge. Leere Felder verwenden den Standard. Gemerkte Zuordnungen und der Katalog haben Vorrang.")
                        .font(.callout).foregroundStyle(.secondary)
                    Toggle("Regex-Treffer automatisch für den Druck übernehmen", isOn: $automatic)
                    Text("Nur ohne aktiven Katalog und mit ausgefülltem Regex und Typcode. Prüfe, dass die Vorlage unterschiedliche Produkte eindeutig benennt. Gedruckt wird erst auf Klick.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Regeln zurücksetzen") { automatic = false; pattern = ""; template = "" }
                }
            }.formStyle(.grouped)
        }
        .task(id: sample) {
            warning = ""
            if image == nil { message = "Vorschau wird erstellt …" }
            do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
            do {
                let output = try drawing(layout)
                image = LabelPreviewRenderer.image(from: try LabelRenderer.render(pdfData: output.pdf, format: format))
                boxes = output.boxes
                if boxes[selection] == nil { selection = .name }
            } catch { image = nil; boxes = [:]; message = error.localizedDescription }
        }
    }

    private var canvas: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / format.widthMM, proxy.size.height / format.heightMM)
            if let image {
                ZStack(alignment: .topLeading) {
                    Image(nsImage: image).interpolation(.none).resizable().background(.white)
                    ForEach(ProductLayout.Field.allCases) { field in
                        if let rect = boxes[field] {
                            let active = field == selection
                            Rectangle()
                                .fill(Color.accentColor.opacity(active ? 0.1 : 0.001))
                                .overlay(Rectangle().strokeBorder(Color.accentColor.opacity(active ? 1 : 0.25), lineWidth: 1))
                                .frame(width: rect.width * scale, height: rect.height * scale)
                                .offset(x: rect.minX * scale + (active ? drag.width : 0),
                                        y: rect.minY * scale + (active ? drag.height : 0))
                                .accessibilityLabel(field.title)
                                .help(field.title)
                                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                    .updating($drag) { value, state, _ in state = value.translation }
                                    .onChanged { _ in selection = field }
                                    .onEnded { value in
                                        guard abs(value.translation.width) + abs(value.translation.height) >= 3 else { return }
                                        var updated = layout
                                        let dx = (value.translation.width / scale * 2).rounded() / 2
                                        let dy = (value.translation.height / scale * 2).rounded() / 2
                                        updated[field].x = max(1.5, rect.minX + dx)
                                        if dy != 0 { updated[field].y = max(1.5, rect.minY + dy) }
                                        save(updated)
                                    })
                        }
                    }
                }
                .frame(width: format.widthMM * scale, height: format.heightMM * scale)
                .shadow(color: .black.opacity(0.13), radius: 5, y: 2)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            } else {
                Text(message).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(12).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }

    private func adjustment(_ title: String, value: Double, range: ClosedRange<Double>, unit: String,
                            update: @escaping (inout ProductLayout.Placement, Double) -> Void) -> some View {
        Stepper(value: Binding(get: { value }, set: { newValue in edit { update(&$0, newValue) } }),
                in: range, step: 0.5) {
            Text("\(title) \(value, specifier: "%.1f") \(unit)")
        }
    }

    private func edit(_ change: (inout ProductLayout.Placement) -> Void) {
        var updated = layout
        change(&updated[selection])
        save(updated)
    }

    private func save(_ updated: ProductLayout, validating: Bool = true) {
        do {
            if validating { _ = try drawing(updated) }
            prefs.layouts = try updated.saving(in: prefs.layouts, for: format)
            warning = ""
        } catch { warning = error.localizedDescription }
    }

    private func drawing(_ layout: ProductLayout) throws -> ProductLabelWriter.Drawing {
        let rules = ProductTextRules(pattern: pattern, template: template)
        guard let name = rules.extract(example) else {
            throw NSError(domain: "Designer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Regulären Ausdruck und Beispieltitel prüfen."])
        }
        guard let code = rules.code(name: name, kind: variant, profile: store.productProfile) else {
            throw NSError(domain: "Designer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Typcode prüfen. Beispiel ART-{NAME:3}"])
        }
        var draft = prefs.draft(store)
        draft.name = name
        draft.kind = variant
        draft.typeCode = code
        draft.layout = layout
        if draft.manufacturer.isEmpty { draft.manufacturer = "Musterfirma" }
        return try ProductLabelWriter.drawing(draft, format: format)
    }
}
