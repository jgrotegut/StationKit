import SwiftUI
import StationKit

/// The "Share with AI" section of Settings: one switch, on by default
/// (SUITE.md rule 5, "Personal details").
public struct PersonalDetailsSetting: View {
    /// "Teammates become Evaluator 1, 2." Leave out where there are none.
    private var teammates: String?
    @AppStorage(PersonalDetails.settingKey) private var isOn = true

    public init(teammates: String? = "Teammates become Evaluator 1, 2.") { self.teammates = teammates }

    public var body: some View {
        Section {
            Toggle("Remove Personal Details", isOn: $isOn)
        } header: {
            Text("Share with AI")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(isOn
                     ? [teammates, "Names, emails and phone numbers found in your notes are replaced."].compactMap { $0 }.joined(separator: " ")
                     : "Your text is sent as written, with any names in it.")
                if isOn { OnDeviceLabel() }
            }
        }
    }
}

/// "Before you share": the one stop before anything goes to AI. Shows the
/// possible personal details with Review, and the app's own "no notes" line.
/// Show it only when `needed`; with nothing to say, share right away.
public struct ShareCheckSheet: View {
    /// A line of the app's own, such as "2 tasks have no notes".
    public struct Nudge {
        var title: String, detail: String, button: String
        var action: () -> Void
        public init(title: String, detail: String, button: String = "Add Notes", action: @escaping () -> Void) {
            self.title = title; self.detail = detail; self.button = button; self.action = action
        }
    }

    @State private var details: [PersonalDetails.Detail]
    private var nudge: Nudge?
    private var namesChecked: Bool
    private var includesScreenshots: Bool
    private var actionTitle: String
    private var buttonStyle: PrimaryButtonStyle
    private var share: ([PersonalDetails.Detail]) -> Void
    @Environment(\.dismiss) private var dismiss

    /// `namesChecked` is `PersonalDetails.canFindNames`, or true when the
    /// switch is off. `share` gets the details as the person left them, for
    /// `PersonalDetails.replace`, after the sheet has started to close.
    public init(details: [PersonalDetails.Detail], namesChecked: Bool = true, nudge: Nudge? = nil, includesScreenshots: Bool = false,
                actionTitle: String, buttonStyle: PrimaryButtonStyle,
                share: @escaping ([PersonalDetails.Detail]) -> Void) {
        _details = State(initialValue: details)
        self.namesChecked = namesChecked; self.nudge = nudge; self.includesScreenshots = includesScreenshots
        self.actionTitle = actionTitle; self.buttonStyle = buttonStyle; self.share = share
    }

    /// Screenshots alone don't call for the sheet, only a line in it.
    public static func needed(details: [PersonalDetails.Detail], namesChecked: Bool = true, nudge: Nudge?) -> Bool {
        !details.isEmpty || !namesChecked || nudge != nil
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !details.isEmpty {
                        NavigationLink {
                            PersonalDetailsReview(details: $details)
                        } label: {
                            row(PersonalDetails.summary(details), PersonalDetails.replacedSummary(details)) {
                                Text("Review").foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !namesChecked {
                        row("Names weren't checked", "This device can't find names yet. Look for them in your notes.") { EmptyView() }
                    }
                    if let nudge {
                        row(nudge.title, nudge.detail) {
                            Button(nudge.button) { dismiss(); nudge.action() }
                                #if os(iOS)
                                // Beside plain text, so not by color alone.
                                .buttonStyle(.borderless)
                                .fontWeight(.semibold)
                                #endif
                        }
                    }
                } footer: {
                    if includesScreenshots { Text("Screenshots aren't checked. Look for names in them.") }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Before you share")
            .suiteMacSheet()
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                #if os(macOS)
                ToolbarItem(placement: .confirmationAction) { Button(actionTitle, action: finish) }
                #endif
            }
            #if os(iOS)
            .safeAreaInset(edge: .bottom) {
                Button(action: finish) { Text(actionTitle).frame(maxWidth: .infinity, minHeight: 32) }
                    .buttonStyle(buttonStyle)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
            #endif
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        // At half height iOS makes a sheet see-through, and the page's main
        // button showed as a colored glow behind these pages.
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
        #else
        .frame(width: 460, height: 340)
        #endif
    }

    private func finish() { dismiss(); share(details) }

    private func row(_ title: String, _ detail: String, @ViewBuilder trailing: () -> some View) -> some View {
        AdaptiveStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }
}

/// Every possible detail with its own switch. On means replaced.
struct PersonalDetailsReview: View {
    @Binding var details: [PersonalDetails.Detail]

    var body: some View {
        Form {
            Section {
                ForEach($details) { $detail in
                    Toggle(isOn: $detail.isReplaced) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place(detail)).font(.footnote).foregroundStyle(.secondary)
                            line(detail)
                            if detail.isReplaced {
                                Text("Was: \(detail.text)").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityLabel("Replace \(detail.text), \(detail.kind.title.lowercased())")
                    .accessibilityHint(place(detail))
                }
            } header: {
                Text("On means replaced")
            } footer: {
                Text("This check can miss things. Your own file keeps the original text.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Personal details")
        .suiteMacSheet()
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func place(_ d: PersonalDetails.Detail) -> String {
        d.count > 1 ? "\(d.place) and \(d.count - 1) more" : d.place
    }

    private func line(_ d: PersonalDetails.Detail) -> Text {
        Text(d.before) + Text(d.isReplaced ? d.replacement : d.text).bold() + Text(d.after)
    }
}

#Preview {
    ShareCheckSheet(details: [.init(kind: .email, text: "maya@example.com", place: "Note · P3 · Step 5", before: "Signed in as ")],
                    nudge: .init(title: "2 tasks have no notes", detail: "A line on why helps most") {},
                    actionTitle: "Copy for AI",
                    buttonStyle: PrimaryButtonStyle(fill: StationPalette.brand(.usabilityLab), label: StationPalette.ink)) { _ in }
}
