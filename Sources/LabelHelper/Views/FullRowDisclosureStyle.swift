import SwiftUI

/// The entire header acts as a button. Controls in the expanded content stay independent.
struct FullRowDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(spacing: 10) {
                    configuration.label
                        .multilineTextAlignment(.leading)
                        .fontWeight(.medium)
                    Spacer(minLength: 4)
                    Image(systemName: configuration.isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DisclosureHeaderStyle())
            .accessibilityValue(configuration.isExpanded ? "Ausgeklappt" : "Eingeklappt")
            if configuration.isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    configuration.content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }
        }
    }
}

private struct DisclosureHeaderStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 7)
                    .fill(hovering || configuration.isPressed
                          ? Color.accentColor.opacity(configuration.isPressed ? 0.21 : 0.12)
                          : Color.primary.opacity(0.045))
            }
            .onHover { hovering = $0 }
    }
}
