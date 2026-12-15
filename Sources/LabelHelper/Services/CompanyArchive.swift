import Foundation

/// Profile exports contain configuration only. Orders, postage, secrets and update state never travel.
struct CompanyArchive {
    private static let keys: Set<String> = [
        "senderName", "senderStreet", "senderPostalCode", "senderCity", "senderCountry",
        "selectedLabelFormatID", "lastLetterLabelFormatID", "labelStockMode", "customLabelWidthMM",
        "customLabelHeightMM", "addressLabelDesign", "postageStampPlacement", "combinedLabel",
        "continuousExtraFeedMM", "postageLabelFormatID", "postageCutGuides", "letterFlowAutoCopyTracking",
        "productLabelManufacturer", "productLabelAddress", "productLabelEmail", "productLabelIncludeContact",
        "productLabelFormat", "productLayouts", "autoProductRules", "productProfileDisabled", "batchWithPostage", "batchPostageAmount",
        "printSpeed", "printDensity", "etsyShop", "etsyAutoImport", "productNamePattern", "typeCodePattern", "dhlEmail", "automaticBackup"
    ]
    private static func allowed(_ key: String) -> Bool {
        keys.contains(key) || key.hasPrefix("productLabel.match.")
    }

    static func encode(name: String, defaults: UserDefaults, catalog: URL) throws -> Data {
        var object: [String: Any] = ["version": 1, "name": name,
            "settings": defaults.dictionaryRepresentation().filter { allowed($0.key) }]
        if FileManager.default.fileExists(atPath: catalog.path) {
            _ = try ProductProfile.load(from: catalog)
            object["catalog"] = try Data(contentsOf: catalog)
        }
        return try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
    }

    let name: String
    let settings: [String: Any]
    let catalog: Data?

    init(data: Data) throws {
        guard data.count <= 8_000_000,
              let object = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              object["version"] as? Int == 1, let title = object["name"] as? String,
              let values = object["settings"] as? [String: Any],
              values.allSatisfy({ Self.allowed($0.key) && ($0.value is String || $0.value is NSNumber || $0.value is Data) })
        else { throw CocoaError(.fileReadCorruptFile) }
        name = title
        settings = values
        catalog = object["catalog"] as? Data
    }
}
