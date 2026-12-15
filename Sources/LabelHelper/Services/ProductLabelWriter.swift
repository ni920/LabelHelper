import AppKit
import CoreText
import CryptoKit
import LabelCore

struct ProductLayout: Codable, Equatable {
    enum Field: String, CaseIterable, Identifiable {
        case name, kind, code, maker, address, email
        var id: String { rawValue }
        var title: String {
            switch self {
            case .name: "Produktname"
            case .kind: "Variante"
            case .code: "Typcode"
            case .maker: "Hersteller"
            case .address: "Anschrift"
            case .email: "E-Mail"
            }
        }
        var fontSize: Double { self == .name ? 12 : self == .code ? 11 : 9 }
    }

    struct Placement: Codable, Equatable {
        var x = 2.5
        var y: Double? // nil keeps the field in the automatic text flow
        var size: Double
    }

    private var fields: [String: Placement] = [:]
    subscript(field: Field) -> Placement {
        get { fields[field.rawValue] ?? Placement(size: field.fontSize) }
        set { fields[field.rawValue] = newValue }
    }

    static func key(_ format: LabelFormat) -> String {
        "\(format.widthMM)x\(format.heightMM)"
    }

    static func read(_ data: Data, for format: LabelFormat) -> Self {
        (try? JSONDecoder().decode([String: Self].self, from: data))?[key(format)] ?? Self()
    }

    func saving(in data: Data, for format: LabelFormat) throws -> Data {
        var layouts = data.isEmpty ? [:] : try JSONDecoder().decode([String: Self].self, from: data)
        layouts[Self.key(format)] = self
        return try JSONEncoder().encode(layouts)
    }
}

struct ProductLabelDraft: Equatable {
    var layout = ProductLayout()
    var name = ""
    var kind = ""
    var typeCode = ""
    var manufacturer = ""
    var includeContact = false
    var address = ""
    var email = ""

    func suggestedCode(using profile: ProductProfile? = nil) -> String? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if let code = profile?.suggestedCode(name: name, kind: kind) { return code }
        let cleaned = (name + " " + kind).folding(options: [.diacriticInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "de_DE")).uppercased()
        let slug = cleaned.components(separatedBy: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789").inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        guard !slug.isEmpty else { return nil }
        return slug.count <= 40 ? slug : nil
    }
}

enum ProductLabelWriter {
    enum InputError: LocalizedError {
        case missingFields, invalidCode, missingContact, doesNotFit, collision

        var errorDescription: String? {
            switch self {
            case .missingFields: "Bitte Produktname, Typcode und Hersteller eintragen."
            case .invalidCode: "Der Typcode darf 1–40 Zeichen enthalten: A–Z, 0–9, Bindestrich, Punkt oder Unterstrich."
            case .missingContact: "Für ein Etikett mit Kontaktdaten bitte die vollständige Postanschrift und E-Mail eintragen."
            case .collision: "Felder überlappen sich. Verschiebe das Feld oder nutze die automatische Höhe."
            case .doesNotFit: "Der Text passt nicht lesbar auf dieses Etikett. Wähle ein größeres Format oder kürze den Produktnamen."
            }
        }
    }

    struct Drawing {
        let pdf: Data
        let boxes: [ProductLayout.Field: CGRect] // millimetres from top left
    }

    static func makePDF(_ draft: ProductLabelDraft, format: LabelFormat) throws -> Data {
        try drawing(draft, format: format).pdf
    }

    static func drawing(_ draft: ProductLabelDraft, format: LabelFormat) throws -> Drawing {
        func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        let name = trimmed(draft.name), code = trimmed(draft.typeCode), maker = trimmed(draft.manufacturer)
        let address = trimmed(draft.address), email = trimmed(draft.email)
        guard !name.isEmpty, !code.isEmpty, !maker.isEmpty else { throw InputError.missingFields }
        guard ProductProfile.validCode(code) else { throw InputError.invalidCode }
        if draft.includeContact, address.isEmpty || !email.contains("@") || email.contains(where: \.isWhitespace) {
            throw InputError.missingContact
        }
        guard name.count <= 120, draft.kind.count <= 120, maker.count <= 120, !draft.includeContact || (address.count <= 240 && email.count <= 120) else {
            throw InputError.doesNotFit
        }

        let pt = 72.0 / 25.4
        var bounds = CGRect(x: 0, y: 0, width: format.widthMM * pt, height: format.heightMM * pt)
        var frames: [CTFrame] = []
        var boxes: [ProductLayout.Field: CGRect] = [:]
        var cursor = 2.5
        func line(_ field: ProductLayout.Field, _ value: String) throws {
            let placement = draft.layout[field]
            let x = placement.x, y = placement.y ?? cursor
            let available = (format.widthMM - x - 1.5) * pt
            guard (7...24).contains(placement.size), x >= 1.5, y >= 1.5,
                  available >= placement.size, y < format.heightMM else { throw InputError.doesNotFit }
            let content = NSAttributedString(string: value, attributes: [
                .font: NSFont.systemFont(ofSize: placement.size, weight: field == .name || field == .code ? .semibold : .regular),
                .foregroundColor: NSColor.black
            ])
            let setter = CTFramesetterCreateWithAttributedString(content)
            let measure = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                CGSize(width: available, height: .greatestFiniteMagnitude), nil)
            let height = ceil(measure.height) + 0.5
            let box = CGRect(x: x, y: y, width: measure.width / pt, height: height / pt)
            guard box.maxY <= format.heightMM - 1.5, measure.width <= available + 0.01 else { throw InputError.doesNotFit }
            guard !boxes.values.contains(where: { $0.intersection(box).height > 0.001 && $0.intersection(box).width > 0.001 })
            else { throw InputError.collision }
            let rect = CGRect(x: x * pt, y: bounds.height - box.maxY * pt, width: available, height: height)
            let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: rect, transform: nil), nil)
            guard CTFrameGetVisibleStringRange(frame).length == content.length else { throw InputError.doesNotFit }
            boxes[field] = box
            frames.append(frame)
            cursor = max(cursor, box.maxY)
        }
        try line(.name, name)
        if !trimmed(draft.kind).isEmpty { try line(.kind, trimmed(draft.kind)) }
        try line(.code, "Typ: \(code)")
        try line(.maker, "Hersteller: \(maker)")
        if draft.includeContact {
            try line(.address, address)
            try line(.email, email)
        }

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else {
            throw LabelRendererError.cannotCreateBitmap
        }
        context.beginPDFPage(nil)
        context.textMatrix = .identity
        for frame in frames { CTFrameDraw(frame, context) }
        context.endPDFPage()
        context.closePDF()
        return Drawing(pdf: data as Data, boxes: boxes)
    }
}

/// Only order lines from the current order are used, not recipient data or prior orders.
struct ProductLabelOrder: Equatable {
    let orderID: String
    let packingNote: String

    struct Line: Equatable, Identifiable {
        let id: Int
        let title: String
        let quantity: Int?
        let product: Match?

        struct Match: Equatable, Codable {
            let name: String
            let kind: String
            let code: String
        }
    }

    let lines: [Line]

    init(orderID: String, packingNote: String, profile: ProductProfile? = nil, automaticRules: ProductTextRules? = nil) {
        self.orderID = orderID
        self.packingNote = packingNote
        let rows = packingNote.split(whereSeparator: \.isNewline)
        let deadline = Date().addingTimeInterval(0.08)
        let parsed: [Line] = rows.enumerated().map { index, raw in
            let text = raw.trimmingCharacters(in: .whitespaces)
            guard let prefix = text.range(of: #"^[0-9]{1,3}\s*[×xX]\s+"#, options: .regularExpression),
                  let quantity = Int(text.prefix(while: \.isNumber)), quantity > 0 else {
                return Line(id: index, title: text, quantity: nil, product: nil)
            }
            let title = String(text[prefix.upperBound...])
            let segments = title.components(separatedBy: " · ")
            guard !segments[0].contains(" × "), segments[0] != "Artikelname fehlt" else {
                return Line(id: index, title: text, quantity: nil, product: nil)
            }
            let options = Array(segments.dropFirst())
            var product = profile?.resolve(title: segments[0], options: options)
            // A catalog may intentionally exclude an item or reject a conflicting variant.
            if profile == nil, let automaticRules, !automaticRules.pattern.isEmpty,
               !automaticRules.template.isEmpty, rows.count <= ProductLabelBatch.maximumLabels,
               Date() < deadline, let name = automaticRules.extract(segments[0]) {
                let kind = options.joined(separator: " · ")
                if let code = automaticRules.code(name: name, kind: kind, profile: nil) {
                    product = Line.Match(name: name, kind: kind, code: code)
                }
            }
            return Line(id: index, title: title, quantity: quantity, product: product)
        }
        // Short templates can map different names or variants to the same code.
        if profile == nil, automaticRules != nil {
            let grouped = Dictionary(grouping: parsed.compactMap(\.product), by: \.code)
            let conflicts = Set(grouped.filter { group in group.value.contains { $0 != group.value.first } }.keys)
            lines = parsed.map { line in
                guard let match = line.product, conflicts.contains(match.code) else { return line }
                return Line(id: line.id, title: line.title, quantity: line.quantity, product: nil)
            }
        } else {
            lines = parsed
        }
    }

}

/// Remember only confirmed product fields. Quantity always comes from the current order.
/// Hash the complete title including variants so no raw order text is stored in preferences.
struct ProductLabelRules {
    let defaults: UserDefaults
    var profileName: String? = nil

    private func key(_ title: String) -> String {
        let scoped = (profileName.map { $0 + "\u{0}" } ?? "") + title
        let digest = SHA256.hash(data: Data(scoped.precomposedStringWithCanonicalMapping.utf8))
        return "productLabel.match." + Data(digest).base64EncodedString()
    }

    func save(_ match: ProductLabelOrder.Line.Match?, for line: ProductLabelOrder.Line) {
        guard line.quantity != nil else { return }
        guard let match else { defaults.removeObject(forKey: key(line.title)); return }
        defaults.set(try? JSONEncoder().encode(match), forKey: key(line.title))
    }

    func match(_ line: ProductLabelOrder.Line) -> ProductLabelOrder.Line.Match? {
        guard line.quantity != nil, let data = defaults.data(forKey: key(line.title)) else { return nil }
        return try? JSONDecoder().decode(ProductLabelOrder.Line.Match.self, from: data)
    }

    func corrections(for order: ProductLabelOrder) -> [Int: ProductLabelBatch.Correction] {
        var result: [Int: ProductLabelBatch.Correction] = [:]
        for line in order.lines {
            guard let saved = match(line), let quantity = line.quantity else { continue }
            result[line.id] = .init(name: saved.name, kind: saved.kind, code: saved.code, quantity: quantity)
        }
        return result
    }
}

struct ProductLabelBatch {
    struct Correction {
        let name: String
        let kind: String
        let code: String
        let quantity: Int
    }

    struct Job {
        let raster: LabelRaster
        let quantity: Int
    }

    enum PlanError: LocalizedError {
        case noPositions, unresolved, tooMany, layout(String)

        var errorDescription: String? {
            switch self {
            case .noPositions: "Keine Etsy-Artikeldaten für diese Bestellung."
            case .unresolved: "Bitte unklare Artikel oder fehlende Stückzahlen zuerst prüfen."
            case .tooMany: "Der Ein-Klick-Druck ist auf 100 Etiketten pro Bestellung begrenzt."
            case .layout(let message): message
            }
        }
    }

    static let maximumLabels = 100

    static func positions(_ order: ProductLabelOrder, corrections: [Int: Correction]) -> [Correction?] {
        order.lines.map { line in
            if let correction = corrections[line.id] { return correction }
            guard let product = line.product, let quantity = line.quantity else { return nil }
            return Correction(name: product.name, kind: product.kind, code: product.code, quantity: quantity)
        }
    }

    static func make(order: ProductLabelOrder, corrections: [Int: Correction],
                     profile: ProductLabelDraft, render: (ProductLabelDraft) throws -> LabelRaster) throws -> [Job] {
        let positions = positions(order, corrections: corrections)
        guard !positions.isEmpty else { throw PlanError.noPositions }
        let resolved = positions.compactMap { $0 }
        guard resolved.count == positions.count, resolved.allSatisfy({ (1...999).contains($0.quantity) }) else {
            throw PlanError.unresolved
        }
        guard resolved.reduce(0, { $0 + $1.quantity }) <= maximumLabels else { throw PlanError.tooMany }

        return try resolved.map { item in
            var draft = profile
            draft.name = item.name
            draft.kind = item.kind
            draft.typeCode = item.code
            do { return Job(raster: try render(draft), quantity: item.quantity) }
            catch { throw PlanError.layout("\(item.name) · \(item.code): \(error.localizedDescription)") }
        }
    }

    @MainActor
    static func send(_ jobs: [Job], using submit: (LabelRaster) async throws -> Void,
                     onConfirmed: (Int) throws -> Void) async throws {
        var count = 0
        for job in jobs {
            for _ in 0..<job.quantity {
                try await submit(job.raster)
                count += 1
                try onConfirmed(count)
            }
        }
    }
}
