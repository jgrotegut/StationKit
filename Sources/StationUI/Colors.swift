import SwiftUI
import StationKit

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public extension Color {
    /// A colour that adapts to light and dark appearance on every platform.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #elseif canImport(AppKit)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(rgb: isDark ? dark : light)
        })
        #endif
    }
}

#if canImport(UIKit)
public extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
#elseif canImport(AppKit)
public extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
#endif

public extension Color {
    /// Light-only colour from hex, for exported slides (always on white).
    init(hex: String) {
        let v = UInt32(hex, radix: 16) ?? 0
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// A rounded pastel badge with dark text: "2.6", "3 · Major".
public struct SeverityBadge: View {
    public var text: String
    public var fill: Color
    public var minWidth: CGFloat

    public init(text: String, fill: Color, minWidth: CGFloat = 44) {
        self.text = text; self.fill = fill; self.minWidth = minWidth
    }

    public var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(StationPalette.ink)
            .padding(.horizontal, 8)
            .frame(minWidth: minWidth, minHeight: 28)
            .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Small coloured dot used in legends.
public struct SeverityDot: View {
    public var color: Color
    public var size: CGFloat

    public init(color: Color, size: CGFloat = 10) { self.color = color; self.size = size }

    public var body: some View {
        Circle().fill(color).frame(width: size, height: size).accessibilityHidden(true)
    }
}

public extension Color {
    /// A light/dark colour from two hex strings ("EE9595").
    init(lightHex: String, darkHex: String) {
        self.init(light: UInt32(lightHex, radix: 16) ?? 0, dark: UInt32(darkHex, radix: 16) ?? 0)
    }
}

/// Colours every Research Station app shares. Fills are pastel, so text on
/// them is always dark `ink`. Each app adds its own accent, and nothing
/// else: every gray, white and black comes from here (Jason, Dec 2026).
public enum StationPalette {
    /// Severity fill for 0–4 (Nielsen, higher is worse).
    public static func severity(_ value: Int) -> Color {
        let h = SuiteSeverity.fillHex[min(max(value, 0), 4)]
        return Color(lightHex: h.light, darkHex: h.dark)
    }

    /// Edge for an unselected severity chip: 3:1 on white in light mode.
    public static func severityEdge(_ value: Int) -> Color {
        let v = min(max(value, 0), 4)
        return Color(lightHex: SuiteSeverity.edgeHex[v], darkHex: SuiteSeverity.fillHex[v].dark)
    }

    /// The app's brand colour (its icon overlap).
    public static func brand(_ app: SuiteApp) -> Color {
        Color(lightHex: app.brandHex.light, darkHex: app.brandHex.dark)
    }

    public static let notApplicableEdge = Color(light: 0x7C7C80, dark: 0x8E8E93)
    /// Status icons that must reach 3:1 on white (system green/orange don't).
    public static let success = Color(light: 0x248A3D, dark: 0x30D158)
    public static let favorite = Color(light: 0xB25000, dark: 0xFF9F0A)
    /// Something to look at, not a failure. The same orange as `favorite`.
    public static let warning = favorite
    /// Error text: at least 4.5:1 on every background in both modes.
    public static let errorText = Color(light: 0xC62828, dark: 0xF4A6A6)
    public static let track = Color(light: 0xC7C7CC, dark: 0x48484A)
    /// Text drawn on top of a pastel fill.
    public static let ink = Color(light: 0x1C1C1E, dark: 0x1C1C1E)
    public static let notApplicable = Color(light: 0xAEAEB2, dark: 0x8E8E93)
    #if os(macOS)
    // On the Mac the content area is darker than the sidebar beside it, in
    // light and dark mode, so the two read as separate areas (Jason, Dec 2026).
    public static let card = Color(light: 0xFFFFFF, dark: 0x262629)
    public static let groupedBackground = Color(light: 0xE9EAEE, dark: 0x141416)
    /// The Mac sidebar: lighter than `groupedBackground`.
    public static let sidebar = Color(light: 0xFFFFFF, dark: 0x2C2C2F)
    /// Neutral fill: not rated yet, neutral labels, filters that are off.
    /// Darker than on iPhone, to show on the darker content area.
    public static let unrated = Color(light: 0xD3D4DA, dark: 0x3A3A3C)
    #else
    public static let card = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    public static let groupedBackground = Color(light: 0xF2F2F7, dark: 0x000000)
    /// Neutral fill: not rated yet, neutral labels, filters that are off.
    public static let unrated = Color(light: 0xE5E5EA, dark: 0x3A3A3C)
    #endif
}

public extension View {
    /// The light sidebar, on the Mac. Put it on the sidebar's list. Does
    /// nothing on iPhone and iPad.
    @ViewBuilder func suiteMacSidebar() -> some View {
        #if os(macOS)
        scrollContentBackground(.hidden)
            .background(StationPalette.sidebar.ignoresSafeArea())
        #else
        self
        #endif
    }

    /// The darker content area, on the Mac. Put it on the split view's detail
    /// column: lists and forms inside it show this color too. Does nothing on
    /// iPhone and iPad.
    @ViewBuilder func suiteMacContent() -> some View {
        #if os(macOS)
        scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StationPalette.groupedBackground.ignoresSafeArea())
        #else
        self
        #endif
    }
}
