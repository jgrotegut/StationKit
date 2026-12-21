import SwiftUI

/// A short message at the bottom of the screen that goes away on its own,
/// with an optional Undo: "Step deleted · Undo".
///
/// Use it for small removals that don't ask first. Deleting a whole item
/// (evaluation, test, board) asks first instead.
///
///     @State private var toast: SuiteToast?
///     …
///     .suiteToast($toast)
///     toast = SuiteToast("Step deleted") { restore(step) }
public struct SuiteToast: Identifiable {
    public let id = UUID()
    public var text: String
    public var undo: (@MainActor () -> Void)?

    public init(_ text: String, undo: (@MainActor () -> Void)? = nil) {
        self.text = text
        self.undo = undo
    }

    /// Long enough to read, and longer when there is something to tap.
    var seconds: Double { undo == nil ? 2.5 : 6 }
}

public extension View {
    /// Shows `toast` over the bottom of this view until it times out, is
    /// undone, or is replaced. With VoiceOver on, a toast with Undo stays
    /// until it's used or closed, so there's time to reach it.
    func suiteToast(_ toast: Binding<SuiteToast?>) -> some View {
        modifier(SuiteToastModifier(toast: toast))
    }
}

private struct SuiteToastModifier: ViewModifier {
    @Binding var toast: SuiteToast?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast {
                    SuiteToastView(toast: toast, showsClose: voiceOver && toast.undo != nil) { self.toast = nil }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .id(toast.id)
                }
            }
            .animation(.easeOut(duration: 0.2), value: toast?.id)
            .task(id: toast?.id) {
                guard let shown = toast else { return }
                AccessibilityNotification.Announcement(
                    shown.undo == nil ? shown.text : "\(shown.text). Undo is available."
                ).post()
                if voiceOver && shown.undo != nil { return }
                try? await Task.sleep(for: .seconds(shown.seconds))
                if !Task.isCancelled, toast?.id == shown.id { toast = nil }
            }
    }
}

struct SuiteToastView: View {
    var toast: SuiteToast
    var showsClose = false
    var close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(toast.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
            if let undo = toast.undo {
                Button("Undo") { undo(); close() }
                    .fontWeight(.semibold)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            if showsClose {
                Button("Close", systemImage: "xmark") { close() }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .background(Color(light: 0x2C2C2E, dark: 0x48484A), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Undo") {
    @Previewable @State var toast: SuiteToast? = SuiteToast("Step deleted") {}
    List { Button("Delete") { toast = SuiteToast("Step deleted") {} } }
        .suiteToast($toast)
}
