import SwiftUI

/// A notice above the list, with what the person can do about it.
struct NoticeRow<Action: View>: View {
    let systemImage: String
    let text: LocalizedStringResource
    var detail: LocalizedStringResource?
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // No fixed size here: it would count for the smallest size of the window.
            VStack(alignment: .leading, spacing: 6) {
                Text(plain: text)
                if let detail { Text(plain: detail).foregroundStyle(.secondary) }
                action.controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .overlay(alignment: .bottom) { Divider() }
        .onAppear { AccessibilityNotification.Announcement(String(localized: text)).post() }
    }
}
