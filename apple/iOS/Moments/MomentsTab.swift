import SwiftUI
import TriageKit

/// The photos and videos of an inbox.
struct MomentsTab: View {
    let screen: MainScreenModel

    var body: some View {
        TabFrame(screen: screen) {
            Placeholder(systemImage: MailboxKind.moments.systemImage)
                .navigationTitle(Text(MailboxKind.moments.title))
                .modifier(InboxTitle(screen: screen))
        }
    }
}
