import LabelCore
import SwiftUI

@MainActor
struct ProductPreferences: DynamicProperty {
    @AppStorage("productLabelManufacturer") var manufacturerOverride = ""
    @AppStorage("productLabelAddress") var addressOverride = ""
    @AppStorage("productLabelEmail") var email = ""
    @AppStorage("productLabelIncludeContact") var includeContact = false
    @AppStorage("productLabelFormat") var selectedFormat = LabelFormat.address70x36.id
    @AppStorage("productLayouts") var layouts = Data()

    static let formats: [LabelFormat] = [
        .init(id: "product-50x30", name: "Kompakt", widthMM: 50, heightMM: 30),
        .address70x36, .address89x36, .square50, .product100x50
    ]

    func format(_ store: AppStore) -> LabelFormat {
        if store.labelStockMode == .continuous100 { return .continuous(heightMM: includeContact ? 50 : 36) }
        return Self.formats.first { $0.id == selectedFormat } ?? .address70x36
    }

    func draft(_ store: AppStore) -> ProductLabelDraft {
        let custom = manufacturerOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        var address = addressOverride
        if address.isEmpty, custom.isEmpty, store.senderAddress.isComplete {
            address = [store.senderStreet, store.senderPostalCode + " " + store.senderCity, store.senderCountry].joined(separator: ", ")
        }
        return ProductLabelDraft(layout: ProductLayout.read(layouts, for: format(store)),
                                 manufacturer: custom.isEmpty ? store.senderName : custom,
                                 includeContact: includeContact, address: address, email: email)
    }
}

extension AppStore {
    func productRaster(_ draft: ProductLabelDraft, format: LabelFormat) throws -> LabelRaster {
        let pdf = try ProductLabelWriter.makePDF(draft, format: format)
        return applyingMaterialCutGuide(to: try LabelRenderer.render(pdfData: pdf, format: format))
    }
}
