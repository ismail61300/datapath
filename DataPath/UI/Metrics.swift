import SwiftUI

/// Same values as CoPi / SoundPath's PanelMetrics.
enum Metrics {
    static let panelPadding: CGFloat = 12
    static let containerPadding: CGFloat = 8
    /// Round controls and pills.
    static let controlSize: CGFloat = 30
    /// Cards inside the panel: 15 + 8 = 23.
    static let cardRadius: CGFloat = controlSize / 2 + containerPadding
    /// The panel around the cards: 23 + 12 = 35.
    static let panelRadius: CGFloat = cardRadius + panelPadding
    static let panelWidth: CGFloat = 380
    static let panelHeight: CGFloat = 560
    /// Side of one of the two square status cards.
    static let squareCard: CGFloat = (panelWidth - 2 * panelPadding - 8) / 2
    /// Fixed frame of the symbol in the square cards' headers.
    static let headerSymbol: CGFloat = 28
}

/// `primary.opacity(0.05)` card with concentric corners.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(Metrics.containerPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(Color.primary.opacity(0.05)))
    }
}

/// 30 pt capsule button on `.quaternary`, like SoundPath's pills.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: Metrics.controlSize)
            .background(Capsule().fill(.quaternary))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
