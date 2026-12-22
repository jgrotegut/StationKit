import SwiftUI
#if os(macOS)
import AppKit
#endif

public extension View {
    /// The shared content gray for a sheet or the Settings window, on the Mac.
    /// The system's own window color takes a tint from the desktop picture,
    /// which looks brown beside the suite's grays (Jason, Dec 2026). Put it on
    /// the sheet's page, inside its navigation stack: the title bar takes its
    /// color from there. A page pushed in the stack needs it too. Does nothing
    /// on iPhone and iPad.
    @ViewBuilder func suiteMacSheet() -> some View {
        #if os(macOS)
        scrollContentBackground(.hidden)
            .presentationBackground(StationPalette.groupedBackground)
            .toolbarBackground(StationPalette.groupedBackground, for: .windowToolbar)
            .toolbarBackground(.visible, for: .windowToolbar)
            .background(WindowColor())
        #else
        self
        #endif
    }
}

#if os(macOS)
/// Colors the window itself. A sheet's title and button bars are see-through,
/// and SwiftUI has no way to color what's behind them. If macOS changes how a
/// sheet is built, the bars go back to the system's color and nothing breaks.
private struct WindowColor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            // A sheet gets its own background after its content.
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func apply() {
            guard let window else { return }
            window.backgroundColor = NSColor(StationPalette.groupedBackground)
            // A window of its own (Settings) has a title bar to see through.
            if window.sheetParent == nil { window.titlebarAppearsTransparent = true }
            for case let effect as NSVisualEffectView in window.contentView?.superview?.subviews ?? [] {
                effect.isHidden = true
            }
        }
    }
}
#endif
