import AppKit
import CoreText
import LabelCore

struct ProductLabelDraft: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case figure = "Dekofigur"
        case keyring = "Schlüsselanhänger"

        var id: String { rawValue }
        var suffix: String { self == .figure ? "FIG" : "KEY" }
    }

    var name = ""
    var kind = Kind.figure
    var typeCode = ""
    var manufacturer = ""
    var includeContact = false
    var address = ""
    var email = ""

    var suggestedCode: String? {
        let cleaned = name.folding(options: [.diacriticInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "de_DE")).uppercased()
        let slug = cleaned.components(separatedBy: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789").inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        guard !slug.isEmpty else { return nil }
        let base = ["BRUNO": "BRU", "CAPLO": "CAP"][slug] ?? slug
        return "WB-\(String(base.prefix(24)))-\(kind.suffix)"
    }
}

enum ProductLabelWriter {
    enum InputError: LocalizedError {
        case missingFields, invalidCode, missingContact, doesNotFit

        var errorDescription: String? {
            switch self {
            case .missingFields: "Bitte Produktname, Typcode und Hersteller eintragen."
            case .invalidCode: "Der Typcode darf 1–40 Zeichen enthalten: A–Z, 0–9, Bindestrich, Punkt oder Unterstrich."
            case .missingContact: "Für ein Etikett mit Kontaktdaten bitte die vollständige Postanschrift und E-Mail eintragen."
            case .doesNotFit: "Der Text passt nicht lesbar auf dieses Etikett. Wähle ein größeres Format oder kürze den Produktnamen."
            }
        }
    }

    static func makePDF(_ draft: ProductLabelDraft, format: LabelFormat) throws -> Data {
        func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        let name = trimmed(draft.name), code = trimmed(draft.typeCode), maker = trimmed(draft.manufacturer)
        let address = trimmed(draft.address), email = trimmed(draft.email)
        guard !name.isEmpty, !code.isEmpty, !maker.isEmpty else { throw InputError.missingFields }
        guard code.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$", options: .regularExpression) != nil,
              code.utf8.count == code.count, !code.contains(where: \.isNewline) else { throw InputError.invalidCode }
        if draft.includeContact, address.isEmpty || !email.contains("@") || email.contains(where: \.isWhitespace) {
            throw InputError.missingContact
        }
        guard name.count <= 120, maker.count <= 120, !draft.includeContact || (address.count <= 240 && email.count <= 120) else {
            throw InputError.doesNotFit
        }

        let content = NSMutableAttributedString(string: "")
        func line(_ value: String, size: CGFloat, weight: NSFont.Weight = .regular) {
            if content.length > 0 { content.append(NSAttributedString(string: "\n")) }
            content.append(NSAttributedString(string: value, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: NSColor.black
            ]))
        }
        line(name, size: 12, weight: .semibold)
        line(draft.kind.rawValue, size: 9)
        line("Typ: \(code)", size: 11, weight: .semibold)
        line("Hersteller: \(maker)", size: 9)
        if draft.includeContact {
            line(address, size: 9)
            line(email, size: 9)
        }

        let pt = 72.0 / 25.4
        var bounds = CGRect(x: 0, y: 0, width: format.widthMM * pt, height: format.heightMM * pt)
        let area = bounds.insetBy(dx: 2.5 * pt, dy: 2.5 * pt)
        let framesetter = CTFramesetterCreateWithAttributedString(content)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: area, transform: nil), nil)
        guard CTFrameGetVisibleStringRange(frame).length == content.length else { throw InputError.doesNotFit }

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else {
            throw LabelRendererError.cannotCreateBitmap
        }
        context.beginPDFPage(nil)
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
