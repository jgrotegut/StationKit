import SwiftUI
import StationKit

// The launch animation every Research Station app uses. The pieces of each
// app's icon start off screen and come together, and the app's colour
// appears where they overlap. Each app moves in its own way:
// - Heuristic Eval: the square and the lens meet along the diagonal.
// - Usability Lab: the phone rises, then the circle drops onto it with a bounce.
// - Findings Hub: three cards arrive one after another and stack, like grouping.
// About 1.3 seconds, never blocks touches; with Reduce Motion the mark fades in.

/// One shape of an app's icon, in the icon's 0–100 design units.
struct MarkPiece {
    var rect: CGRect
    /// Corner radius in design units; nil for a circle.
    var radius: CGFloat?
    var fill: Color
    /// Where the piece comes from (any length; it is normalised).
    var from: CGVector
    var delay: Double
}

/// The app's colour, drawn where `fill`'s shape is inside `mask`'s shape.
struct MarkOverlap { var fill: Int; var mask: Int }

struct MarkRecipe {
    var pieces: [MarkPiece]
    var overlaps: [MarkOverlap]
    var overlapColor: Color
    var spring: Spring
    var animation: Animation { .spring(spring) }

    static let blue = Color(light: 0xABC7F3, dark: 0x9FBFF2)
    static let green = Color(light: 0xB0E1C2, dark: 0x9AD7B6)

    static func of(_ app: SuiteApp) -> MarkRecipe {
        switch app {
        case .heuristicEval:
            return MarkRecipe(
                pieces: [
                    MarkPiece(rect: CGRect(x: 17, y: 17, width: 44, height: 44), radius: 12, fill: blue, from: CGVector(dx: -1, dy: -1), delay: 0),
                    MarkPiece(rect: CGRect(x: 37, y: 37, width: 46, height: 46), radius: nil, fill: green, from: CGVector(dx: 1, dy: 1), delay: 0)
                ],
                overlaps: [MarkOverlap(fill: 1, mask: 0)],
                overlapColor: Color(light: 0xF08484, dark: 0xF69898),
                spring: Spring(duration: 0.9, bounce: 0.18))
        case .usabilityLab:
            return MarkRecipe(
                pieces: [
                    MarkPiece(rect: CGRect(x: 47, y: 18, width: 34, height: 64), radius: 10, fill: blue, from: CGVector(dx: 0, dy: 1), delay: 0),
                    MarkPiece(rect: CGRect(x: 19, y: 28, width: 44, height: 44), radius: nil, fill: green, from: CGVector(dx: -0.3, dy: -1), delay: 0.18)
                ],
                overlaps: [MarkOverlap(fill: 1, mask: 0)],
                overlapColor: Color(light: 0xEEC654, dark: 0xF6D87F),
                spring: Spring(duration: 0.75, bounce: 0.32))
        case .findingsHub:
            func tile(_ x: CGFloat, _ y: CGFloat, _ fill: Color, from: CGVector, delay: Double) -> MarkPiece {
                MarkPiece(rect: CGRect(x: x, y: y, width: 34, height: 34), radius: 9, fill: fill, from: from, delay: delay)
            }
            return MarkRecipe(
                pieces: [
                    tile(13, 15, blue, from: CGVector(dx: -1, dy: -0.4), delay: 0),
                    tile(33, 33, green, from: CGVector(dx: 1, dy: -0.6), delay: 0.12),
                    tile(53, 51, blue, from: CGVector(dx: 0.2, dy: 1), delay: 0.24)
                ],
                overlaps: [MarkOverlap(fill: 1, mask: 0), MarkOverlap(fill: 2, mask: 1)],
                overlapColor: Color(light: 0xAB96EC, dark: 0xC1B1F5),
                spring: Spring(duration: 0.7, bounce: 0.12))
        }
    }
}

/// An app's mark (its icon without the background). `travel` gives, per
/// piece, how far it still is from its place, in points along its direction;
/// all zero is the finished mark.
public struct SuiteMark: View {
    var app: SuiteApp
    var size: CGFloat
    var travel: [CGFloat]

    public init(app: SuiteApp, size: CGFloat, travel: [CGFloat] = []) {
        self.app = app; self.size = size; self.travel = travel
    }

    public var body: some View {
        let recipe = MarkRecipe.of(app)
        let u = size / 100
        ZStack {
            ForEach(recipe.pieces.indices, id: \.self) { i in
                piece(recipe.pieces[i], i, u, color: recipe.pieces[i].fill, highlight: 1, shadow: true)
            }
            ForEach(recipe.overlaps.indices, id: \.self) { k in
                let o = recipe.overlaps[k]
                piece(recipe.pieces[o.fill], o.fill, u, color: recipe.overlapColor, highlight: 1.4, shadow: false)
                    .mask { shape(recipe.pieces[o.mask], o.mask, u) }
            }
        }
        .frame(width: size, height: size)
    }

    private func center(_ p: MarkPiece, _ i: Int, _ u: CGFloat) -> CGPoint {
        let t = i < travel.count ? travel[i] : 0
        let len = max(hypot(p.from.dx, p.from.dy), 0.001)
        return CGPoint(x: p.rect.midX * u + p.from.dx / len * t, y: p.rect.midY * u + p.from.dy / len * t)
    }

    private func outline(_ p: MarkPiece, _ u: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: (p.radius ?? p.rect.width / 2) * u, style: p.radius == nil ? .circular : .continuous)
    }

    private func shape(_ p: MarkPiece, _ i: Int, _ u: CGFloat) -> some View {
        outline(p, u).frame(width: p.rect.width * u, height: p.rect.height * u).position(center(p, i, u))
    }

    private func piece(_ p: MarkPiece, _ i: Int, _ u: CGFloat, color: Color, highlight: Double, shadow: Bool) -> some View {
        GlassShape(shape: outline(p, u), color: color, unit: u * 10.24, highlight: highlight, shadow: shadow)
            .frame(width: p.rect.width * u, height: p.rect.height * u)
            .position(center(p, i, u))
    }
}

/// A pastel shape shaded like the icons' Liquid Glass layers: a soft
/// highlight from the top left, a bright rim on the lit edge, and a gentle
/// shadow. `unit` is points per 1024-grid unit.
struct GlassShape<S: InsettableShape>: View {
    var shape: S
    var color: Color
    var unit: CGFloat
    var highlight: Double = 1
    var shadow = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let lift = (scheme == .dark ? 0.28 : 0.5) * highlight
        shape
            .fill(color)
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(min(lift, 0.8)), .white.opacity(0)],
                                          startPoint: .topLeading, endPoint: .center))
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(min(0.9 * highlight, 1)), .white.opacity(0.05), .white.opacity(0.35)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 6 * unit)
            }
            .shadow(color: .black.opacity(shadow ? (scheme == .dark ? 0.5 : 0.12) : 0), radius: 24 * unit, y: 14 * unit)
    }
}

/// White in light mode and charcoal in dark, like the app icons. It starts as
/// one flat colour, because that's all a launch screen can show: each app's
/// `UILaunchScreen` uses the same two values, so nothing jumps. In dark mode
/// the icons' soft gradient then fades in.
struct SplashBackground: View {
    var settled: Bool

    var body: some View {
        Color(light: 0xFFFFFF, dark: 0x1F2024)
            .overlay {
                LinearGradient(colors: [Color(light: 0xFFFFFF, dark: 0x2A2C31), Color(light: 0xFFFFFF, dark: 0x141416)],
                               startPoint: .top, endPoint: .bottom)
                    .opacity(settled ? 1 : 0)
                    .animation(.easeOut(duration: 0.4), value: settled)
            }
    }
}

/// The launch animation. Put it above the app's root view and remove it in
/// `onFinished` (for example with a 0.35 s fade).
public struct SuiteSplashView: View {
    var app: SuiteApp
    var onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived: [Bool] = []
    @State private var shown = false

    public init(app: SuiteApp, onFinished: @escaping () -> Void) {
        self.app = app; self.onFinished = onFinished
    }

    public static let markSize: CGFloat = 168

    public var body: some View {
        let recipe = MarkRecipe.of(app)
        GeometryReader { geo in
            // Far enough that each piece starts fully off screen.
            let offscreen = max(geo.size.width, geo.size.height) / 2 + Self.markSize
            ZStack {
                SplashBackground(settled: reduceMotion ? shown : !arrived.isEmpty)
                SuiteMark(app: app, size: Self.markSize,
                          travel: recipe.pieces.indices.map { i in
                              reduceMotion || (i < arrived.count && arrived[i]) ? 0 : offscreen
                          })
                    .opacity(reduceMotion && !shown ? 0 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task {
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.3)) { shown = true }
                try? await Task.sleep(for: .milliseconds(600))
            } else {
                arrived = Array(repeating: false, count: recipe.pieces.count)
                try? await Task.sleep(for: .milliseconds(50))
                var elapsed = 0.0
                for (i, p) in recipe.pieces.enumerated() {
                    if p.delay > elapsed {
                        try? await Task.sleep(for: .milliseconds(Int((p.delay - elapsed) * 1000)))
                        elapsed = p.delay
                    }
                    withAnimation(recipe.animation) { arrived[i] = true }
                }
                try? await Task.sleep(for: .milliseconds(Int((1.2 - elapsed) * 1000)))
            }
            onFinished()
        }
    }
}

public extension SuiteSplashView {
    /// How far each piece still is from its place `time` seconds into the
    /// animation, for drawing frames outside SwiftUI (e.g. the design GIFs).
    static func travel(app: SuiteApp, time: Double, offscreen: CGFloat) -> [CGFloat] {
        let r = MarkRecipe.of(app)
        return r.pieces.map { p in
            let t = time - p.delay
            guard t > 0 else { return offscreen }
            let v = r.spring.value(target: 1.0, time: t)
            return offscreen * CGFloat(1 - v)
        }
    }
}

#Preview("Heuristic Eval") { SuiteSplashView(app: .heuristicEval) {} }
#Preview("Usability Lab") { SuiteSplashView(app: .usabilityLab) {} }
#Preview("Findings Hub") { SuiteSplashView(app: .findingsHub) {} }
