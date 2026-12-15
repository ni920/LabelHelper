import AppKit
import CoreText
import CryptoKit
import LabelCore

struct ProductLabelDraft: Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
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
            let kind: ProductLabelDraft.Kind
            let code: String
        }
    }

    let lines: [Line]

    init(orderID: String, packingNote: String) {
        self.orderID = orderID
        self.packingNote = packingNote
        lines = packingNote.split(whereSeparator: \.isNewline).enumerated().map { index, raw in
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
            let product = Self.resolve(title: segments[0], variants: Array(segments.dropFirst()))
            return Line(id: index, title: title, quantity: quantity, product: product)
        }
    }

    private static let names = [
        "bruno": "Bruno", "caplo": "Caplo", "kaplo": "Caplo", "milo": "Milo", "cheddar": "Cheddar",
        "bello": "Bello", "benno": "Benno", "fino": "Fino", "fips": "Fips", "melli": "Melli",
        "momo": "Momo", "nori": "Nori", "toffi": "Toffi", "balu": "Balu", "pumpy": "Pumpy", "pumpi": "Pumpi",
        "lumi": "Lumi", "nala": "Nala", "pufi": "Pufi", "rosi": "Rosi", "rudi": "Rudi",
        "sally": "Sally", "wuschi": "Wuschi"
    ]

    private static func resolve(title: String, variants: [String]) -> Line.Match? {
        let titleWords = words(title)
        let optionWords = Set(variants.flatMap { words($0) })
        let combined = titleWords.union(optionWords)
        let candidates = Set(combined.compactMap { names[$0] })
        guard candidates.count == 1, let name = candidates.first,
              combined.isDisjoint(with: ["set", "bundle", "duo", "paket", "sortiert", "mini", "miniatur",
                                         "gross", "groesse", "große", "xl", "figurenset", "paar", "digital", "stl", "datei"]) else { return nil }

        let keyTerms: Set<String> = ["schlusselanhanger", "schluesselanhaenger", "anhanger", "anhaenger", "keychain", "keyring"]
        let figureTerms: Set<String> = ["dekofigur", "deko", "standfigur", "sammelfigur", "tierfigur", "dekoration", "figur"]
        func kinds(in words: Set<String>) -> (key: Bool, figure: Bool) {
            (!words.isDisjoint(with: keyTerms), !words.isDisjoint(with: figureTerms))
        }
        let options = kinds(in: optionWords)
        let named = kinds(in: titleWords)
        guard !(options.key && options.figure) else { return nil }
        let kind: ProductLabelDraft.Kind
        if options.key, !named.figure || named.key { kind = .keyring }
        else if options.figure, !named.key || named.figure { kind = .figure }
        else if options.key || options.figure { return nil }
        else if named.key && !named.figure { kind = .keyring }
        else if named.figure && !named.key { kind = .figure }
        else { return nil }

        let proposed = ProductLabelDraft(name: name, kind: kind)
        guard let code = proposed.suggestedCode else { return nil }
        return .init(name: name, kind: kind, code: code)
    }

    private static func words(_ value: String) -> Set<String> {
        let folded = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
        return Set(folded.components(separatedBy: .alphanumerics.inverted).filter { !$0.isEmpty })
    }
}

/// Remember only confirmed product fields. Quantity always comes from the current order.
/// Hash the complete title including variants so no raw order text is stored in preferences.
struct ProductLabelRules {
    let defaults: UserDefaults

    private func key(_ title: String) -> String {
        let digest = SHA256.hash(data: Data(title.precomposedStringWithCanonicalMapping.utf8))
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
        let kind: ProductLabelDraft.Kind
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
