import LabelCore
import SwiftUI

struct ShippingTaskPicker: View {
    var disabled: Bool
    var choose: (GuidedShippingJourney.Task) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Neuer Versand").font(.largeTitle.weight(.semibold))
            HStack(spacing: 12) {
                Button { choose(.letter) } label: {
                    Label("Brief vorbereiten", systemImage: "envelope")
                }
                .buttonStyle(.borderedProminent)
                Button { choose(.parcel) } label: {
                    Label("Paketlabel öffnen …", systemImage: "shippingbox")
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            Text("Etsy-Bestellungen kannst du direkt aus dem Browser übernehmen.")
                .foregroundStyle(.secondary)
            Button { choose(.postage) } label: {
                Label("Briefmarken drucken", systemImage: "rectangle.stack")
            }
            .buttonStyle(.link)
        }
        .disabled(disabled)
    }
}
