import SwiftUI

public extension View {
    /// A bar that stays at the bottom while a list scrolls under it: the main
    /// button of a screen. There is no strip behind it; rows fade into the
    /// background just above the bar and are gone by the time they reach it
    /// (Jason, Dec 2026). The system's own soft edge (iOS 26) let rows show
    /// around the button, and earlier systems don't have it.
    ///
    /// Put it on the list or scroll view. Don't give `bar` a background.
    /// - Parameters:
    ///   - inSheet: no longer needed: a sheet with `suiteMacSheet()` has the
    ///     same color as the content area.
    ///   - background: the color behind the list, where it isn't the
    ///     system's: a panel that draws its own.
    func suiteBottomBar<Bar: View>(inSheet: Bool = false, background: Color? = nil,
                                   @ViewBuilder bar: () -> Bar) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            // The room for the fade is part of the bar, so an empty bar
            // leaves no gap.
            bar()
                .frame(maxWidth: .infinity)
                .padding(.top, BottomFade.room)
                .background { BottomFade(color: background ?? BottomFade.color(inSheet: inSheet)) }
        }
    }
}

private struct BottomFade: View {
    static let height: CGFloat = 28
    /// Most of the fade is below the end of the list, so it doesn't dim the
    /// last row.
    static let room: CGFloat = 20
    var color: Color

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.height)
            color.ignoresSafeArea(edges: .bottom)
        }
        .padding(.top, Self.room - Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func color(inSheet: Bool) -> Color {
        #if os(macOS)
        StationPalette.groupedBackground
        #else
        // The system's, so it follows the lighter gray of dark mode sheets.
        Color(uiColor: .systemGroupedBackground)
        #endif
    }
}
