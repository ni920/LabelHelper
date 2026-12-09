import Foundation

public struct LetterShipmentFlow: Identifiable, Codable, Equatable, Sendable {
    public enum ReprintSelection: String, Codable, CaseIterable, Identifiable, Sendable {
        case address, stamp, both
        public var id: Self { self }
        public var title: String {
            switch self {
            case .address: "Nur Adresse"
            case .stamp: "Nur Briefmarke"
            case .both: "Adresse und Briefmarke"
            }
        }
        public var actionTitle: String {
            switch self {
            case .address: "Adresse erneut drucken"
            case .stamp: "Briefmarke erneut drucken"
            case .both: "Beide erneut drucken"
            }
        }
    }

    public enum Stage: String, Codable, Sendable {
        case ready, printingAddress, addressPrinted, printingStamp, completed, addressCheck, stampCheck
        public var title: String {
            switch self {
            case .ready: "Bereit"
            case .printingAddress: "1/2 · Adresse wird gedruckt"
            case .addressPrinted: "Adresse gedruckt · Briefmarke ausstehend"
            case .printingStamp: "2/2 · Briefmarke wird gedruckt"
            case .completed: "Adresse und Briefmarke gedruckt"
            case .addressCheck: "Adressausdruck prüfen"
            case .stampCheck: "Briefmarkenausdruck prüfen"
            }
        }
    }
    public let id: UUID
    public let createdAt: Date
    public let recipientName: String
    public let orderID: String?
    public let stamp: PostageStamp
    public let addressJob: PrintJob
    public let stampJob: PrintJob
    public var stage: Stage
    public var errorMessage: String?
    public var reprintSelection: ReprintSelection?
    /// Address and stamp are one label: `stampJob` prints both, `addressJob` is the same job.
    private let combined: Bool?

    public var isCombined: Bool { combined == true }
    public var needsPostagePrint: Bool { reprintSelection != .address }

    public var statusTitle: String {
        if isCombined {
            let isReprint = reprintSelection != nil
            switch stage {
            case .ready, .addressPrinted: return isReprint ? "Bereit zum erneuten Druck" : "Bereit"
            case .printingAddress, .printingStamp: return isReprint ? "Etikett wird erneut gedruckt" : "Etikett wird gedruckt"
            case .completed: return isReprint ? "Etikett erneut gedruckt" : "Etikett mit Briefmarke gedruckt"
            case .addressCheck, .stampCheck: return "Etikettausdruck prüfen"
            }
        }
        guard let reprintSelection else { return stage.title }
        switch stage {
        case .ready: return "Bereit zum erneuten Druck"
        case .printingAddress: return "Adresse wird erneut gedruckt"
        case .addressPrinted: return "Briefmarke steht noch aus"
        case .printingStamp: return "Briefmarke wird erneut gedruckt"
        case .completed:
            switch reprintSelection {
            case .address: return "Adresse erneut gedruckt"
            case .stamp: return "Briefmarke erneut gedruckt"
            case .both: return "Adresse und Briefmarke erneut gedruckt"
            }
        case .addressCheck, .stampCheck: return stage.title
        }
    }

    public init(id: UUID, recipientName: String, orderID: String?, stamp: PostageStamp,
                addressJob: PrintJob, stampJob: PrintJob, createdAt: Date = Date(), stage: Stage = .ready, isCombined: Bool = false) {
        self.id = id; self.createdAt = createdAt; self.recipientName = recipientName; self.orderID = orderID
        self.stamp = stamp; self.addressJob = addressJob; self.stampJob = stampJob; self.stage = stage
        combined = isCombined ? true : nil
    }
}
