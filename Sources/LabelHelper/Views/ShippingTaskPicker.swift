import LabelCore
import SwiftUI

struct ShippingTaskPicker: View {
    let appStore: AppStore
    let choose: (ShippingRoute.Task) -> Void

    var body: some View {
        Button("Etsy-CSV …") { appStore.requestFileImport(.etsyCSV) }
        Button("DHL-PDF …") { choose(.parcel) }
        Button { choose(.letter) } label: { Label("Neuer Brief", systemImage: "plus") }
            .keyboardShortcut("n")
    }
}
