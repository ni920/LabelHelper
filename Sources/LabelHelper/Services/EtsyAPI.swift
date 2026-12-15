import CryptoKit
import Foundation
import Security
import LabelCore

enum EtsyFailure: LocalizedError {
    case setup, callback, account, keychain, response, http(Int), pages
    var errorDescription: String? {
        switch self {
        case .setup: "Keystring, Shared Secret und registrierte HTTPS-Rückleitungsadresse prüfen."
        case .callback: "Anmeldung abgebrochen, abgelaufen oder für eine andere Firma bestimmt. Bitte erneut anmelden."
        case .account: "Das angemeldete Etsy-Konto passt nicht zum Shop dieser Firma."
        case .keychain: "Etsy-Zugang im Schlüsselbund nicht verfügbar. Zugriff prüfen oder erneut anmelden."
        case .response: "Etsy hat unvollständige Daten geliefert. Es wurde nichts importiert."
        case .http(401), .http(400): "Etsy hat die Zugangsdaten abgelehnt. Bitte neu anmelden."
        case .http(403): "Etsy hat den Zugriff verweigert. Berechtigungen prüfen."
        case .http(429): "Etsy-Anfragelimit erreicht. Bitte später erneut versuchen."
        case .http(let code): "Etsy meldet HTTP \(code)."
        case .pages: "Mehr als 1.000 offene Bestellungen. Bitte CSV verwenden."
        }
    }
}

struct EtsyLogin {
    static let centralCallback = "https://nico-saia.com/labelhelper/etsy/callback"
    let key: String
    let secret: String
    let redirect: String
    let state: String
    let verifier: String
    let started = Date()

    static func base64(_ bytes: Data) -> String {
        bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init(key: String, secret: String, redirect: String = EtsyLogin.centralCallback) throws {
        guard [key, secret].allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) } }),
              let url = URLComponents(string: redirect), url.scheme == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.url != nil
        else { throw EtsyFailure.setup }
        self.key = key
        self.secret = secret
        self.redirect = redirect
        state = UUID().uuidString
        verifier = Self.base64(Data((0..<32).map { _ in UInt8.random(in: 0...255) }))
    }

    var authorizationURL: URL {
        var url = URLComponents(string: "https://www.etsy.com/oauth/connect")!
        url.queryItems = ["response_type":"code", "client_id":key, "redirect_uri":redirect,
                          "scope":"transactions_r", "state":state, "code_challenge_method":"S256",
                          "code_challenge":Self.base64(Data(SHA256.hash(data: Data(verifier.utf8))))]
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return url.url!
    }

    func code(_ url: URL) throws -> String {
        guard Date().timeIntervalSince(started) < 600,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = parts.queryItems, parts.fragment == nil else { throw EtsyFailure.callback }
        var base = parts
        base.query = nil
        guard base.string == redirect || base.string == "munbyn-labeler://etsy-auth",
              items.filter({ $0.name == "state" }).map(\.value) == [state],
              !items.contains(where: { $0.name == "error" }),
              items.filter({ $0.name == "code" }).count == 1,
              let value = items.first(where: { $0.name == "code" })?.value, !value.isEmpty
        else { throw EtsyFailure.callback }
        return value
    }
}

struct EtsySession: Codable {
    struct Token: Codable {
        let access_token, refresh_token: String
        let expires_in: Int
        var owner: Int64? {
            guard let dot = access_token.firstIndex(of: ".") else { return nil }
            return Int64(access_token[..<dot])
        }
    }
    struct Shop: Codable {
        let shop_id, user_id: Int64
        let shop_name: String
    }
    let key, secret: String
    let shop: Shop
    var token: Token
    var expires: Date
}

struct EtsyVault {
    let companyID: String
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "LabelHelper") + ".etsy.v3",
         kSecAttrAccount as String: companyID]
    }
    func save(_ session: EtsySession) throws {
        let fields: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(session),
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(fields) { _, rhs in rhs } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw EtsyFailure.keychain }
    }
    func read() throws -> EtsySession {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess, let bytes = item as? Data,
              let session = try? JSONDecoder().decode(EtsySession.self, from: bytes) else { throw EtsyFailure.keychain }
        return session
    }
    func remove() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw EtsyFailure.keychain }
    }
}

struct EtsyPage: Decodable {
    let count: Int
    let results: [Receipt]
    struct Receipt: Decodable {
        let receipt_id, seller_user_id: Int64
        let is_paid, is_shipped: Bool
        let status: String
        let name, first_line, second_line, zip, city, state, country_iso: String?
        let transactions: [Item]
    }
    struct Item: Decodable {
        let title: String?
        let quantity: Int
        let is_digital: Bool
        let variations: [Variation]?
        let shipping_method, shipping_upgrade: String?
    }
    struct Variation: Decodable { let formatted_value: String? }

    func orders(owner: Int64, shopID: Int64) throws -> [BatchOrder] {
        func clean(_ string: String?) -> String {
            (string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return try results.compactMap { receipt in
            guard receipt.seller_user_id == owner, receipt.receipt_id > 0 else { throw EtsyFailure.account }
            guard receipt.is_paid, !receipt.is_shipped, receipt.status.lowercased() == "paid" else { return nil }
            let items = receipt.transactions.filter { !$0.is_digital }
            guard !items.isEmpty else { return nil }
            let note = items.map { item in
                let title = clean(item.title)
                let variants = (item.variations ?? []).map { clean($0.formatted_value) }
                guard !title.isEmpty, (1...999).contains(item.quantity), !variants.contains("") else {
                    return "Bitte prüfen · " + title
                }
                return "\(item.quantity) × " + ([title] + variants).joined(separator: " · ")
            }.joined(separator: "\n")
            let country = clean(receipt.country_iso)
            let recipient = RecipientAddress(name: clean(receipt.name), street1: clean(receipt.first_line),
                street2: clean(receipt.second_line), postalCode: clean(receipt.zip), city: clean(receipt.city),
                state: clean(receipt.state), country: country)
            let methods = items.map { item in
                let upgrade = clean(item.shipping_upgrade)
                return upgrade.isEmpty ? clean(item.shipping_method) : upgrade
            }
            let method = Array(Set(methods.filter { !$0.isEmpty })).sorted().joined(separator: " · ")
            return BatchOrder(orderID: String(receipt.receipt_id), recipient: recipient,
                              excluded: !recipient.isComplete || country.isEmpty, packingNote: note, etsyAPIShop: shopID, etsyShippingMethod: method.isEmpty ? nil : method,
                              etsyShippingKind: ShippingKind.classify(methods))
        }
    }
}

private final class EtsyRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct EtsyAPI {
    let key, secret: String
    var transport: (URLRequest) async throws -> (Data, Int) = { request in
        let session = URLSession(configuration: .ephemeral, delegate: EtsyRedirectPolicy(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private func request<T: Decodable>(_ path: String, bearer: String? = nil, form: [String:String]? = nil) async throws -> T {
        guard let url = URL(string: "https://api.etsy.com/v3/" + path) else { throw EtsyFailure.response }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.setValue(key + ":" + secret, forHTTPHeaderField: "x-api-key")
        if let bearer { req.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        if let form {
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var body = URLComponents()
            body.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        }
        let (data, status) = try await transport(req)
        guard status == 200 else { throw EtsyFailure.http(status) }
        guard let result = try? JSONDecoder().decode(T.self, from: data) else { throw EtsyFailure.response }
        return result
    }

    func connect(_ login: EtsyLogin, code: String) async throws -> EtsySession {
        let token: EtsySession.Token = try await request("public/oauth/token", form: [
            "grant_type":"authorization_code", "client_id":key, "redirect_uri":login.redirect,
            "code":code, "code_verifier":login.verifier])
        guard let owner = token.owner, owner > 0 else { throw EtsyFailure.account }
        let shop: EtsySession.Shop = try await request("application/users/\(owner)/shops", bearer: token.access_token)
        guard shop.user_id == owner, shop.shop_id > 0, !shop.shop_name.isEmpty else { throw EtsyFailure.account }
        return EtsySession(key: key, secret: secret, shop: shop, token: token,
                           expires: Date().addingTimeInterval(Double(token.expires_in)))
    }

    func refresh(_ session: EtsySession) async throws -> EtsySession {
        var next = session
        next.token = try await request("public/oauth/token", form: [
            "grant_type":"refresh_token", "client_id":key, "refresh_token":session.token.refresh_token])
        guard next.token.owner == session.shop.user_id else { throw EtsyFailure.account }
        next.expires = Date().addingTimeInterval(Double(next.token.expires_in))
        return next
    }

    private struct ReceiptStatus: Decodable {
        let receipt_id, seller_user_id: Int64
        let is_shipped: Bool
        let status: String

        var closed: Bool {
            is_shipped || ["completed", "shipped", "canceled", "cancelled"].contains(status.lowercased())
        }
    }

    struct StatusCheck {
        var closed: [UUID: BatchOrder] = [:]
        var unresolved = 0
    }

    // Absence from the filtered list alone is not evidence that an order was fulfilled.
    func checkMissing(_ local: [BatchOrder], open: [BatchOrder], session: EtsySession) async throws -> StatusCheck {
        guard session.token.owner == session.shop.user_id else { throw EtsyFailure.account }
        let openIDs = Set(open.map(\.orderID))
        let candidates = local.filter {
            ($0.etsyAPIShop == nil || $0.etsyAPIShop == session.shop.shop_id) &&
            !openIDs.contains($0.orderID) && (Int64($0.orderID) ?? 0) > 0
        }
        var result = StatusCheck()
        for (index, order) in candidates.enumerated() {
            try Task.checkCancellation()
            guard let id = Int64(order.orderID), String(id) == order.orderID else { continue }
            do {
                let path = "application/shops/\(session.shop.shop_id)/receipts/\(id)"
                let receipt: ReceiptStatus = try await request(path, bearer: session.token.access_token)
                guard receipt.receipt_id == id, receipt.seller_user_id == session.shop.user_id else {
                    result.unresolved += 1
                    continue
                }
                if receipt.closed { result.closed[order.id] = order }
                else { result.unresolved += 1 }
            } catch EtsyFailure.http(404), EtsyFailure.http(403), EtsyFailure.response {
                result.unresolved += 1
            } catch {
                try Task.checkCancellation()
                // Stop on rate limits or connection errors. Still import the open orders.
                result.unresolved += candidates.count - index
                break
            }
        }
        return result
    }

    func orders(_ session: EtsySession) async throws -> [BatchOrder] {
        guard session.token.owner == session.shop.user_id else { throw EtsyFailure.account }
        var orders: [BatchOrder] = []
        var offset = 0
        repeat {
            try Task.checkCancellation()
            let path = "application/shops/\(session.shop.shop_id)/receipts?was_paid=true&was_shipped=false&was_canceled=false&limit=100&offset=\(offset)"
            let page: EtsyPage = try await request(path, bearer: session.token.access_token)
            guard page.count <= 1000 else { throw EtsyFailure.pages }
            orders += try page.orders(owner: session.shop.user_id, shopID: session.shop.shop_id)
            offset += page.results.count
            if offset >= page.count { return orders }
            guard !page.results.isEmpty else { throw EtsyFailure.response }
        } while offset < 1000
        throw EtsyFailure.pages
    }
}
