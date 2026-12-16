import SwiftUI

/// A square frame that grows with Dynamic Type, for circles and badges that
/// hold text (step numbers, initials, severity), so numbers never turn
/// into "…" at large sizes.
private struct ScaledSquare: ViewModifier {
    @ScaledMetric private var side: CGFloat

    init(_ side: CGFloat, relativeTo style: Font.TextStyle) {
        _side = ScaledMetric(wrappedValue: side, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.frame(width: side, height: side)
    }
}

/// Drops a line limit at the accessibility text sizes, where a one- or
/// two-line cut would hide most of the text.
private struct AdaptiveLineLimit: ViewModifier {
    var limit: Int
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content.lineLimit(size.isAccessibilitySize ? nil : limit)
    }
}

public extension View {
    func scaledSquare(_ side: CGFloat, relativeTo style: Font.TextStyle = .body) -> some View {
        modifier(ScaledSquare(side, relativeTo: style))
    }

    func adaptiveLineLimit(_ limit: Int) -> some View {
        modifier(AdaptiveLineLimit(limit: limit))
    }
}

/// An HStack that becomes a leading VStack at the accessibility text sizes.
public struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat
    var content: Content
    @Environment(\.dynamicTypeSize) private var size

    public init(spacing: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.spacing = spacing; self.content = content()
    }

    public var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing / 2))
            : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}
