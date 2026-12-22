import SwiftUI

public extension View {
    /// One severity in a row of choices, the same in every app: a colored
    /// edge until it's chosen, then filled with a dark edge. Text on a full
    /// severity color is always ink; on the plain card it follows the mode.
    /// Set the size and font before this.
    func severityChoice(_ value: Int, isOn: Bool, cornerRadius: CGFloat = 12) -> some View {
        choice(fill: StationPalette.severity(value), edge: StationPalette.severityEdge(value),
               isOn: isOn, cornerRadius: cornerRadius)
    }

    /// The same look for another colored choice, such as a task's outcome.
    func choice(fill: Color, edge: Color, isOn: Bool, cornerRadius: CGFloat = 12) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return foregroundStyle(isOn ? StationPalette.ink : Color.primary)
            .background(isOn ? fill : StationPalette.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Color.primary : edge, lineWidth: 2) }
            .contentShape(shape)
    }
}
