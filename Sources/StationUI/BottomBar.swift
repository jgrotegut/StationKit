import SwiftUI

public extension View {
    /// A bar that stays at the bottom while a list scrolls under it: the main
    /// button of a screen. There is no strip behind it; rows fade into the
    /// background just above the bar and are gone by the time they reach it
    /// (Jason, Dec 2026). The system's own soft edge (iOS 26) let rows show
    /// around the button, and earlier systems don't have it.
    ///
    /// Put it on the list or scroll view. Don't give `bar` a background.
    /// - Parameter inSheet: true in a sheet, whose background on the Mac is
    ///   the window's own.
    func suiteBottomBar<Bar: View>(inSheet: Bool = false, @ViewBuilder bar: () -> Bar) -> some View {
        // Space for the fade, so it doesn't dim the last row at the end of a list.
        safeAreaInset(edge: .bottom, spacing: 20) {
            bar().background { BottomFade(color: BottomFade.color(inSheet: inSheet)) }
        }
    }
}

private struct BottomFade: View {
    static let height: CGFloat = 28
    var color: Color

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.height)
            color.ignoresSafeArea(edges: .bottom)
        }
        .padding(.top, -Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func color(inSheet: Bool) -> Color {
        #if os(macOS)
        inSheet ? Color(nsColor: .windowBackgroundColor) : StationPalette.groupedBackground
        #else
        // The system's, so it follows the lighter gray of dark mode sheets.
        Color(uiColor: .systemGroupedBackground)
        #endif
    }
}
