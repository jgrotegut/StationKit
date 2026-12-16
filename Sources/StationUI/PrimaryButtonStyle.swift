import SwiftUI

/// The main call-to-action button. Like `.borderedProminent`, but the label
/// colour is chosen per app, so each accent keeps readable text (Heuristic
/// Eval's light dark-mode blue and Usability Lab's butter need dark ink).
public struct PrimaryButtonStyle: ButtonStyle {
    public var fill: Color
    public var label: Color
    @Environment(\.isEnabled) private var isEnabled

    public init(fill: Color, label: Color) { self.fill = fill; self.label = label }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(label)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
