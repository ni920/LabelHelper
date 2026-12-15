import Foundation
import Security
import LabelCore

enum DHLError: LocalizedError {
    case key, address, selection, response, http(Int), credentials(OSStatus), cart
    var errorDescription: String? {
        switch self {
        case .key: "Bitte zuerst einen DHL-API-Schlüssel für diese Firma und Umgebung hinterlegen."
        case .address: "Bitte eine vollständige deutsche Hausanschrift mit Hausnummer auswählen. Für Packstationen und Sonderadressen das DHL-PDF importieren."
        case .selection: "Bitte DHL-Produkt und gültige E-Mail-Adresse für die Kaufbestätigung angeben."
        case .response: "Unerwartete Antwort von DHL. Bitte den Warenkorb bei DHL prüfen."
        case .http(let code): "DHL meldet HTTP \(code). Zugang, Produkt und Adressdaten prüfen."
        case .credentials(let status): "Schlüsselbund nicht verfügbar (\(status))."
        case .cart: "Bitte eine gültige DHL-Kennung eingeben."
        }
    }
}

struct DHLAccount {
    let companyID: String
    let live: Bool
    var id: String { companyID + (live ? ".production" : ".sandbox") }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "LabelHelper") + ".dhl.private",
         kSecAttrAccount as String: id]
    }

    func save(_ value: String) throws {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: \.isWhitespace) else { throw DHLError.key }
        let fields = [kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String: Any]
        var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(fields) { _, rhs in rhs } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw DHLError.credentials(status) }
    }

    func remove() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw DHLError.credentials(result) }
    }

    func read() throws -> String {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { throw DHLError.key }
        guard status == errSecSuccess, let bytes = item as? Data, let key = String(data: bytes, encoding: .utf8),
              !key.isEmpty else { throw DHLError.credentials(status) }
        return key
    }
}

struct DHLAddress: Codable, Equatable {
    var name2: String
    var street: String
    var streetNumber: String
    var plz: String
    var city: String
    var country: String

    init(name: String, line: String, postalCode: String, city: String, country: String) throws {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard ["de", "deu", "deutschland", "germany"].contains(country.lowercased()),
              !name.trimmingCharacters(in: .whitespaces).isEmpty,
              !city.trimmingCharacters(in: .whitespaces).isEmpty,
              postalCode.range(of: #"^[0-9]{5}$"#, options: .regularExpression) != nil,
              line.range(of: #"(?i)packstation|postfiliale|postfach|paketshop"#, options: .regularExpression) == nil,
              let range = line.range(of: #"\s+[0-9]+\s?[a-zA-Z]?(?:[-/][0-9]+[a-zA-Z]?)?$"#, options: .regularExpression),
              range.lowerBound != line.startIndex else { throw DHLError.address }
        name2 = name
        street = String(line[..<range.lowerBound])
        streetNumber = String(line[range]).trimmingCharacters(in: .whitespaces)
        plz = postalCode
        self.city = city
        self.country = "DEU"
    }

    var summary: String { "\(name2) · \(street) \(streetNumber) · \(plz) \(city)" }
}

struct DHLParcel: Equatable {
    let order: String
    let sender: DHLAddress
    let receiver: DHLAddress
    let email: String
    let product: String

    func body() throws -> Data {
        guard email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil,
              !product.isEmpty else { throw DHLError.selection }
        struct Item: Encodable {
            let type = "ShipmentItem"
            let product: [String: String]
            let address: [String: DHLAddress]
        }
        struct Cart: Encodable {
            let confirmation: [String: String]
            let items: [Item]
        }
        let item = Item(product: ["id": product], address: ["sender": sender, "receiver": receiver])
        return try JSONEncoder().encode(["shoppingcart": Cart(confirmation: ["email": email], items: [item])])
    }
}

private final class NoDHLRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct DHLClient {
    let live: Bool
    let key: String
    private static let session = URLSession(configuration: .ephemeral, delegate: NoDHLRedirect(), delegateQueue: nil)
    private var base: String {
        "https://" + (live ? "api-eu.dhl.com" : "api-sandbox.dhl.com") + "/parcel/de/shipping/of/v1/public/"
    }

    func request(_ path: String, body: Data? = nil, accept: String = "application/json") throws -> URLRequest {
        guard let url = URL(string: base + path), !key.isEmpty else { throw DHLError.key }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.setValue(key, forHTTPHeaderField: "dhl-api-key")
        req.setValue(accept, forHTTPHeaderField: "Accept")
        if let body {
            req.httpMethod = "POST"
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    private func send(_ req: URLRequest, expected: Int = 200) async throws -> Data {
        let (data, reply) = try await Self.session.data(for: req)
        guard let http = reply as? HTTPURLResponse else { throw DHLError.response }
        guard http.statusCode == expected else { throw DHLError.http(http.statusCode) }
        return data
    }

    static func products(_ data: Data) throws -> [String: String] {
        struct Entry: Decodable {
            struct Attributes: Decodable {
                struct Display: Decodable { let text: String? }
                let displayName: Display?
            }
            let attributes: Attributes?
        }
        struct Catalog: Decodable { let products: [String: Entry] }
        let catalog = try JSONDecoder().decode(Catalog.self, from: data)
        guard !catalog.products.isEmpty else { throw DHLError.response }
        return catalog.products.mapValues { $0.attributes?.displayName?.text ?? "" }
    }

    func catalog() async throws -> [String: String] {
        try Self.products(await send(request("catalog/current/products")))
    }

    static func checkout(_ data: Data) throws -> URL {
        struct Envelope: Decodable {
            struct Download: Decodable { let entryUrl: String }
            struct Cart: Decodable { let download: Download }
            let shoppingcart: Cart
        }
        let value = try JSONDecoder().decode(Envelope.self, from: data).shoppingcart.download.entryUrl
        guard let url = URL(string: value), url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              let host = url.host?.lowercased(), host == "dhl.de" || host.hasSuffix(".dhl.de") ||
                host == "dhl.com" || host.hasSuffix(".dhl.com") else { throw DHLError.response }
        return url
    }

    func prepare(_ parcel: DHLParcel) async throws -> URL {
        let data = try await send(request("shopping-carts/pre-paid", body: parcel.body()), expected: 201)
        return try Self.checkout(data)
    }

    func label(pakID: String) async throws -> Data {
        guard pakID.range(of: #"^[A-Za-z0-9_-]{1,128}$"#, options: .regularExpression) != nil else { throw DHLError.cart }
        let pdf = try await send(request("labels/" + pakID, accept: "application/pdf"))
        guard pdf.starts(with: Data("%PDF-".utf8)) else { throw DHLError.response }
        return pdf
    }
}
