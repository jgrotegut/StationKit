import SwiftUI

/// How far a slow job has got, e.g. "Making slides…", slide 4 of 12.
public struct SuiteProgress: Equatable, Sendable {
    public var title: String
    /// What is counted, e.g. "Slide".
    public var unit: String
    public var done: Int
    /// 0 when the count isn't known; the card then shows a spinner.
    public var total: Int

    public init(_ title: String, unit: String = "", done: Int = 0, total: Int = 0) {
        self.title = title; self.unit = unit; self.done = done; self.total = total
    }

    /// "Slide 4 of 12", or nil when the count isn't known.
    public var countLine: String? {
        guard total > 0 else { return nil }
        let line = "\(min(done + 1, total)) of \(total)"
        return unit.isEmpty ? line : "\(unit) \(line)"
    }
}

public extension View {
    /// Shows a card over the app while `progress` isn't nil, so the wait
    /// before a share sheet doesn't look like a freeze. The card waits half a
    /// second first, so quick jobs don't flash it. Taps are blocked from the
    /// start, so nobody starts the job twice. Put it on the app's root view.
    func suiteProgress(_ progress: SuiteProgress?) -> some View {
        modifier(SuiteProgressModifier(progress: progress))
    }
}

private struct SuiteProgressModifier: ViewModifier {
    var progress: SuiteProgress?
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            // The card blocks touches; this keeps VoiceOver and Voice Control
            // from reaching the controls behind it too.
            .accessibilityHidden(progress != nil)
            .overlay {
                if let progress {
                    ZStack {
                        Color.black.opacity(visible ? 0.12 : 0.001).ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture {}
                            .accessibilityHidden(true)
                        if visible { SuiteProgressCard(progress: progress).transition(.opacity) }
                    }
                }
            }
            .animation(.easeOut(duration: 0.15), value: visible)
            .task(id: progress != nil) {
                visible = false
                guard progress != nil else { return }
                try? await Task.sleep(for: .seconds(0.5))
                guard !Task.isCancelled, let progress else { return }
                visible = true
                AccessibilityNotification.Announcement(progress.title).post()
            }
    }
}

struct SuiteProgressCard: View {
    var progress: SuiteProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(progress.title).font(.headline)
            if let line = progress.countLine {
                ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                Text(line).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            } else {
                // Hidden from VoiceOver, which would read its value as "1".
                ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            }
        }
        .padding(20)
        .frame(maxWidth: 300)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .padding(32)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

#Preview {
    List { Text("Results") }
        .suiteProgress(SuiteProgress("Making slides…", unit: "Slide", done: 3, total: 12))
}
