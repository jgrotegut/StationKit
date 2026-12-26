import SwiftUI
import StationKit

/// "Couldn't read this file": what's wrong, then both ways to fix it, with
/// AI or by hand.
public struct FileHelpSheet: View {
    private var help: FileHelp
    private var retryTitle: String
    private var buttonStyle: PrimaryButtonStyle
    private var retry: () -> Void
    @State private var copied = false
    @Environment(\.dismiss) private var dismiss

    /// `retry` runs after the sheet has started to close: open the file
    /// picker again, or go back to where the answer is pasted.
    public init(_ help: FileHelp, retryTitle: String = "Add Fixed File…", buttonStyle: PrimaryButtonStyle, retry: @escaping () -> Void) {
        self.help = help; self.retryTitle = retryTitle; self.buttonStyle = buttonStyle; self.retry = retry
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(help.fileName).font(.headline)
                        Text(help.problem).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let request = help.aiRequest {
                    Section("Fix it with AI") {
                        Text("Paste this request into the AI chat that wrote the file, then add the new file.")
                        Button { copy(request) } label: {
                            Label(copied ? "Copied" : "Copy Request", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                    }
                }
                Section(help.aiRequest == nil ? "How to fix it" : "Fix it yourself") {
                    Text(help.manualFix)
                    if let example = help.example {
                        Text(example)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .accessibilityLabel("Example: \(example)")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Couldn't read this file")
            .suiteMacSheet()
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                #if os(macOS)
                ToolbarItem(placement: .confirmationAction) { Button(retryTitle, action: finish) }
                #endif
            }
            #if os(iOS)
            .safeAreaInset(edge: .bottom) {
                Button(action: finish) { Text(retryTitle).frame(maxWidth: .infinity, minHeight: 32) }
                    .buttonStyle(buttonStyle)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
            #endif
        }
        #if os(macOS)
        .frame(width: 480, height: 470)
        #endif
    }

    private func finish() { dismiss(); retry() }

    private func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copied = true
        AccessibilityNotification.Announcement("Request copied").post()
    }
}
