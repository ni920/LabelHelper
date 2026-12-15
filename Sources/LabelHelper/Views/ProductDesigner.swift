import SwiftUI
import LabelCore

struct ProductDesigner: View {
    @ObservedObject var store: AppStore
    @AppStorage("productNamePattern") private var pattern = ""
    @AppStorage("typeCodePattern") private var template = ""
    @AppStorage("productLabelManufacturer") private var manufacturer = ""
    @State private var example = "Keramik Tasse in Blau"
    @State private var variant = "Blau"
    @State private var image: NSImage?
    @State private var message = ""

    var body: some View {
        VStack(spacing: 10) {
            LabelPaperCanvas(image: image, placeholder: message).frame(height: 165)
            Form {
                Section("Beispiel · 70 × 36 mm") {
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
                    Button("Regeln zurücksetzen") { pattern = ""; template = "" }
                }
            }.formStyle(.grouped)
        }
        .task(id: [example, variant, pattern, template, manufacturer, store.senderName]) {
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            image = nil
            let rules = ProductTextRules(pattern: pattern, template: template)
            guard let name = rules.extract(example) else { message = "Regulären Ausdruck und Beispieltitel prüfen."; return }
            guard let code = rules.code(name: name, kind: variant, profile: store.productProfile) else {
                message = "Typcode prüfen. Beispiel: ART-{NAME:3}"; return
            }
            do {
                let company = manufacturer.isEmpty ? store.senderName : manufacturer
                let draft = ProductLabelDraft(name: name, kind: variant, typeCode: code, manufacturer: company.isEmpty ? "Musterfirma" : company)
                let pdf = try ProductLabelWriter.makePDF(draft, format: .address70x36)
                image = LabelPreviewRenderer.image(from: try LabelRenderer.render(pdfData: pdf, format: .address70x36))
            } catch { message = error.localizedDescription }
        }
    }
}
