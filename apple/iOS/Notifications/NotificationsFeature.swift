import SwiftUI
import TriageKit

extension AppModel {
    /// Shows the message of a tapped notification.
    func show(_ key: MessageKey) {
        screen.clearTheWay()
        screen.open(key)
    }
}

extension MainScreenModel {
    /// Closes everything that would cover a message.
    fileprivate func clearTheWay() {
        isInSettings = false
        isSigningIn = false
        ruleDraft = nil
        sharing.cancel()
        actions.question = nil
        moments.preview.close()
        for reading in readings.values { reading.preview.close() }
        endSelection()
    }

    /// Says that the message of a tapped notification was deleted, in front of the Important messages.
    func showMessageIsGone() {
        clearTheWay()
        tab = .important
        isMessageGone = true
    }
}

struct MessageGoneAlert: ViewModifier {
    @Bindable var screen: MainScreenModel

    func body(content: Content) -> some View {
        content.alert(Text(.Notifications.messageGone), isPresented: $screen.isMessageGone) {}
    }
}

extension AppSettings {
    /// Whether the person does not want to see the offer above the list again.
    var hidesNotificationsOffer: Bool {
        get { value("hidesNotificationsOffer", default: false) }
        set { set(newValue, for: "hidesNotificationsOffer") }
    }
}

/// Offers notifications above the Important messages.
///
/// iOS asks for the permission only once, so the app does not let it ask before the person knows what it is for: the
/// messages are on the screen, this says what is notified, and the question follows a tap.
struct NotificationsOffer: View {
    let screen: MainScreenModel
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters

    var body: some View {
        let model = app.notifications
        let settings = screen.services.settings
        if model.isPermissionKnown, model.permission == .undetermined, settings.notifiesImportant,
            !settings.hidesNotificationsOffer, screen.inbox?.lastSync != nil, screen.reading?.isSelecting != true
        {
            NoticeRow(
                systemImage: "bell.badge", text: .Notifications.offer,
                // The messages stay in sight also with the largest letters.
                detail: hasLargestLetters ? nil : .Notifications.offerDetail
            ) {
                ViewThatFits(in: .horizontal) {
                    HStack { buttons }
                    VStack(alignment: .leading) { buttons }
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button(.Notifications.offerAccept) { Task { await app.notifications.askForPermission() } }
        Button(.Notifications.offerDecline) { screen.services.settings.hidesNotificationsOffer = true }
    }
}
