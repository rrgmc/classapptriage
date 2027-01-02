import SwiftUI

/// A notice as the first row of a list, with what the person can do about it.
struct NoticeRow<Action: View>: View {
    let systemImage: String
    let text: LocalizedStringResource
    var detail: LocalizedStringResource?
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(plain: text)
                if let detail { Text(plain: detail).foregroundStyle(.secondary) }
                // With a style of its own, only the button reacts to a tap, and not the whole row.
                action.buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        // Also next to the camera of an iPhone that lies on its side.
        .listRowBackground(Color(.secondarySystemBackground).ignoresSafeArea(edges: .horizontal))
        .listRowSeparator(.hidden)
        .onAppear { AccessibilityNotification.Announcement(String(localized: text)).post() }
    }
}
