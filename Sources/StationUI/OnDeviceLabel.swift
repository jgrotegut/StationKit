import SwiftUI

/// The suite's one privacy mark: a small lock and "On this device", used instead
/// of a sentence about where data goes (SUITE.md, "Short copy").
///
/// It has no colour of its own, so in a form footer it takes the footer's
/// secondary colour (adding `.secondary` there makes it too faint). In a form
/// row, give it `.foregroundStyle(.secondary)`. Drawn as an HStack, not a Label,
/// so a form row doesn't move the lock into its icon column.
public struct OnDeviceLabel: View {
    public init() {}

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "lock.fill")
                .imageScale(.small)
            Text("On this device")
        }
        .font(.footnote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stays on this device. Nothing is sent anywhere.")
    }
}

#Preview {
    Form {
        Section {
            Text("Row")
            OnDeviceLabel().foregroundStyle(.secondary)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Check each line before you use it.")
                OnDeviceLabel()
            }
        }
    }
}
