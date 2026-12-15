import Foundation

/// An optional local catalog. No product names or naming conventions are built into the app.
struct ProductProfile: Codable {
    struct Entry: Codable {
        let name: String
        let code: String
        let aliases: [String]?

        func matches(_ text: String) -> Bool {
            ([name] + (aliases ?? [])).contains { text.contains(" " + ProductProfile.normalized($0) + " ") }
        }
    }

    let name: String
    let prefix: String
    let products: [Entry]
    let variants: [Entry]
    let exclusions: [String]

    enum ProfileError: LocalizedError {
        case invalid
        var errorDescription: String? {
            "Ungültiges Produktprofil. Namen, Suchbegriffe und eindeutige Typcodes in der JSON-Datei prüfen."
        }
    }

    static func load(from url: URL) throws -> Self {
        let data = try Data(contentsOf: url)
        guard data.count <= 2_000_000, let profile = try? JSONDecoder().decode(Self.self, from: data),
              !normalized(profile.name).isEmpty, !profile.products.isEmpty,
              profile.prefix.isEmpty || validCode(profile.prefix) else { throw ProfileError.invalid }
        for entries in [profile.products, profile.variants] {
            var codes = Set<String>()
            var terms = Set<String>()
            for entry in entries {
                guard validCode(entry.code), codes.insert(entry.code).inserted else { throw ProfileError.invalid }
                let keys = Set(([entry.name] + (entry.aliases ?? [])).map(normalized))
                guard !keys.contains(""), terms.isDisjoint(with: keys) else { throw ProfileError.invalid }
                terms.formUnion(keys)
            }
        }
        let maxName = profile.products.map { $0.code.count }.max() ?? 0
        let maxVariant = profile.variants.map { $0.code.count + 1 }.max() ?? 0
        let prefixLength = profile.prefix.isEmpty ? 0 : profile.prefix.count + 1
        guard prefixLength + maxName + maxVariant <= 40 else { throw ProfileError.invalid }
        return profile
    }

    static func validCode(_ code: String) -> Bool {
        code.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$", options: .regularExpression) != nil &&
            code.utf8.count == code.count && !code.contains(where: \.isNewline)
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
            .components(separatedBy: .alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func code(_ product: Entry, _ variant: Entry?) -> String {
        [prefix, product.code, variant?.code ?? ""].filter { !$0.isEmpty }.joined(separator: "-")
    }

    func suggestedCode(name: String, kind: String) -> String? {
        guard let item = products.first(where: { Self.normalized($0.name) == Self.normalized(name) }) else { return nil }
        if variants.isEmpty && kind.isEmpty { return code(item, nil) }
        guard let variant = variants.first(where: { Self.normalized($0.name) == Self.normalized(kind) }) else { return nil }
        return code(item, variant)
    }

    func resolve(title: String, options: [String]) -> ProductLabelOrder.Line.Match? {
        let headline = " " + Self.normalized(title) + " "
        let details = " " + Self.normalized(options.joined(separator: " ")) + " "
        let all = headline + details
        guard !exclusions.contains(where: { all.contains(" " + Self.normalized($0) + " ") }) else { return nil }
        let candidates = products.filter { $0.matches(all) }
        guard candidates.count == 1, let item = candidates.first else { return nil }
        if variants.isEmpty {
            guard options.isEmpty else { return nil }
            return .init(name: item.name, kind: "", code: code(item, nil))
        }
        let named = variants.filter { $0.matches(headline) }
        let selected = variants.filter { $0.matches(details) }
        let choices = selected.isEmpty ? named : selected
        guard choices.count == 1, let variant = choices.first,
              named.isEmpty || named.contains(where: { $0.code == variant.code }) else { return nil }
        return .init(name: item.name, kind: variant.name, code: code(item, variant))
    }
}
