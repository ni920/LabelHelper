import Foundation
import LabelCore

enum ShippingKind: String, Codable, CaseIterable {
    case undecided, letter, parcel

    var title: String {
        switch self {
        case .undecided: "Bitte wählen"
        case .letter: "Brief"
        case .parcel: "Paket"
        }
    }

    static func classify(_ methods: [String]) -> Self {
        guard let first = methods.first else { return .undecided }
        func classifyMethod(_ method: String) -> Self {
            let words = Set(method.lowercased().split { !$0.isLetter }.map(String.init))
            let letter = !words.isDisjoint(with: ["brief", "briefversand", "grossbrief", "großbrief", "maxibrief", "standardbrief", "kompaktbrief", "letter"])
            let parcel = !words.isDisjoint(with: ["paket", "paketversand", "päckchen", "parcel", "package"])
            guard letter != parcel else { return .undecided }
            return letter ? .letter : .parcel
        }
        let kind = classifyMethod(first)
        return methods.allSatisfy { classifyMethod($0) == kind } ? kind : .undecided
    }
}

struct BatchOrder: Identifiable, Codable, Equatable {
    var id = UUID()
    let orderID: String
    var recipient: RecipientAddress
    // Optional for compatibility with existing saved batches.
    var excluded: Bool? = nil
    var packingNote: String
    var submitted = false
    var etsyAPIShop: Int64?
    var etsyShippingMethod: String?
    var etsyShippingKind: ShippingKind?
    var shippingOverride: ShippingKind?
    var shippingKind: ShippingKind {
        shippingOverride ?? etsyShippingKind ?? (etsyAPIShop == nil ? .letter : .undecided)
    }
    var addressReady: Bool {
        recipient.isComplete && (etsyAPIShop == nil || !recipient.country.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    func matches(_ other: Self) -> Bool {
        if !orderID.isEmpty, orderID != "Unbekannt", !orderID.hasPrefix("Zeile-") {
            return orderID == other.orderID
        }
        return recipient == other.recipient && packingNote == other.packingNote
    }
}

@MainActor
final class OrderBatchStore: ObservableObject {
    typealias Submit = (@escaping (Result<Void, Error>) -> Void) -> Void
    typealias Prepare = (BatchOrder) throws -> Submit

    @Published private(set) var orders: [BatchOrder] = []
    @Published private(set) var running = false
    @Published private(set) var stopping = false
    @Published private(set) var message: String?
    @Published private(set) var storageError: String?
    private let url: URL
    private var activeID: UUID?
    private var completed = 0
    private var total = 0
    private var activeSelection = Set<UUID>()

    init(directory: URL) {
        url = directory.appendingPathComponent("Sammeldruck.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do { orders = try JSONDecoder().decode([BatchOrder].self, from: Data(contentsOf: url)) }
        catch { storageError = "Der gespeicherte Sammeldruck konnte nicht gelesen werden." }
    }

    @discardableResult
    func add(_ additions: [BatchOrder], removing closed: [UUID: BatchOrder] = [:]) -> Bool {
        guard !running, storageError == nil else { return false }
        // Keep edits made while Etsy was responding. Save both changes in one atomic write.
        let retained = closed.isEmpty ? orders : orders.filter { closed[$0.id] != $0 }
        let removed = orders.count - retained.count
        var updated = retained
        var enriched = 0
        for entry in additions {
            if let index = updated.firstIndex(where: { $0.matches(entry) }) {
                if let shop = entry.etsyAPIShop, updated[index].etsyAPIShop == shop,
                   !updated[index].submitted {
                    updated[index].etsyShippingMethod = entry.etsyShippingMethod
                    updated[index].etsyShippingKind = entry.etsyShippingKind
                }
                if updated[index].etsyAPIShop != nil, entry.etsyAPIShop == nil, !updated[index].submitted,
                   !updated[index].addressReady, entry.recipient.isComplete, !entry.recipient.country.isEmpty {
                    updated[index].recipient = entry.recipient
                    // Preserve exclusion until the user checks the recovered address.
                }
                if !updated[index].submitted, updated[index].packingNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   !entry.packingNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    updated[index].packingNote = entry.packingNote
                    enriched += 1
                }
            } else {
                updated.append(entry)
            }
        }
        let recovered = zip(retained, updated).filter { !$0.addressReady && $1.addressReady }.count
        let count = updated.count - retained.count
        guard updated == orders || save(updated) else { return false }
        if removed > 0 {
            message = nil
        } else if recovered > 0 {
            message = "\(recovered) Adressen ergänzt. Bitte prüfen und zum Druck auswählen."
        } else if count > 0 {
            message = "\(count) hinzugefügt · \(updated.count) im Sammeldruck."
        } else {
            message = enriched > 0 ? "\(enriched) Packhinweise ergänzt." : "Bereits im Sammeldruck."
        }
        return true
    }

    func updatePackingNote(_ note: String, for id: UUID) {
        guard !running, storageError == nil,
              let index = orders.firstIndex(where: { $0.id == id && !$0.submitted }),
              orders[index].packingNote != note else { return }
        var updated = orders
        updated[index].packingNote = note
        _ = save(updated)
    }

    func edit(_ id: UUID, change: (inout BatchOrder) -> Void) {
        guard !running, storageError == nil,
              let index = orders.firstIndex(where: { $0.id == id && !$0.submitted }) else { return }
        var updated = orders
        change(&updated[index])
        if updated != orders { _ = save(updated) }
    }

    func select(_ ids: Set<UUID>, included: Bool) {
        guard !running, storageError == nil else { return }
        var updated = orders
        for index in updated.indices where !updated[index].submitted && ids.contains(updated[index].id) {
            updated[index].excluded = !included
        }
        _ = save(updated)
    }

    func remove(_ id: UUID) {
        guard !running, storageError == nil else { return }
        _ = save(orders.filter { $0.id != id })
    }

    func start(selection: Set<UUID>? = nil, prepare: @escaping Prepare) {
        guard !running, storageError == nil else { return }
        activeSelection = Set(orders.filter {
            !$0.submitted && $0.shippingKind == .letter && $0.excluded != true && (selection?.contains($0.id) ?? true)
        }.map(\.id))
        guard !activeSelection.isEmpty else { return }
        completed = 0
        total = activeSelection.count
        stopping = false
        running = true
        next(prepare)
    }

    func stopAfterCurrent() { stopping = true }

    private func next(_ prepare: @escaping Prepare) {
        guard running else { return }
        guard !stopping, let index = orders.firstIndex(where: { !$0.submitted && activeSelection.contains($0.id) }) else {
            finish("\(completed) von \(total) Briefen gedruckt.")
            return
        }
        let entry = orders[index]
        do {
            let submit = try prepare(entry)
            var updated = orders
            updated[index].submitted = true
            // Persist the handoff before any paper moves. An interrupted job
            // can then only be resumed individually from its history entry.
            guard save(updated) else { finish(storageError ?? "Speichern fehlgeschlagen."); return }
            activeID = entry.id
            message = "Brief \(completed + 1) von \(total) · \(entry.recipient.name)"
            submit { [weak self] result in
                guard let self, self.activeID == entry.id else { return }
                self.activeID = nil
                switch result {
                case .success:
                    guard self.save(self.orders.filter { $0.id != entry.id }) else {
                        self.finish(self.storageError ?? "Speichern fehlgeschlagen.")
                        return
                    }
                    self.completed += 1
                    Task { @MainActor in self.next(prepare) }
                case .failure(let error):
                    self.finish("Angehalten bei \(entry.recipient.name). \(error.localizedDescription) Bitte den Auftrag im Label-Verlauf prüfen.")
                }
            }
        } catch {
            finish("Angehalten bei \(entry.recipient.name). \(error.localizedDescription)")
        }
    }

    private func finish(_ text: String) {
        message = text
        stopping = false
        running = false
    }

    private func save(_ updated: [BatchOrder]) -> Bool {
        do {
            try JSONEncoder().encode(updated).write(to: url, options: .atomic)
            orders = updated
            return true
        } catch {
            storageError = "Der Sammeldruck konnte nicht gespeichert werden: \(error.localizedDescription)"
            return false
        }
    }
}
