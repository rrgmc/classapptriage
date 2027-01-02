import SwiftUI
import TriageKit

/// The messages, and the sheets over them: in tabs, or in columns with a sidebar where the window has room for it.
struct MainScreen: View {
    @Bindable var screen: MainScreenModel
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    private var library: MailLibrary { screen.services.library }

    var body: some View {
        GeometryReader { window in
            let arrangement = Arrangement(
                size: window.size, isWide: width == .regular, isHigh: height == .regular)
            ZStack {
                switch arrangement {
                case .columns(let showsSidebar): MainColumns(screen: screen, showsSidebar: showsSidebar)
                case .tabs(let isNarrow):
                    MainTabs(screen: screen).environment(\.horizontalSizeClass, isNarrow ? .compact : .regular)
                }
            }
        }
        // The layouts change below these, so an open sheet stays open.
        .sheet(isPresented: $screen.isSigningIn) { RenewSessionSheet() }
        .sheet(isPresented: $screen.isInSettings) { SettingsSheet(screen: screen) }
        .modifier(NewRuleSheet(screen: screen))
        .modifier(SharingSheets(sharing: screen.sharing))
        .modifier(MessageGoneAlert(screen: screen))
        .onChange(of: library.inboxes, initial: true) { screen.followLibrary() }
        .onChange(of: library.isLoaded) { screen.followLibrary() }
    }
}

/// How a window arranges the messages. It follows the size of the window and never the model of the device.
enum Arrangement: Equatable {
    /// One thing after the other, or the list and the message side by side.
    case tabs(isNarrow: Bool)
    /// As on the Mac: the inboxes, the list and the message. The sidebar can hide at first.
    case columns(showsSidebar: Bool)

    static let sidebarWidth: CGFloat = 230
    static let listWidth: CGFloat = 290
    /// With less, the system lays the list over the message.
    static let messageWidth: CGFloat = 447

    /// `isWide` and `isHigh` are what the system says of the window.
    init(size: CGSize, isWide: Bool, isHigh: Bool) {
        if !isWide || size.width < Self.listWidth + Self.messageWidth {
            self = .tabs(isNarrow: true)
        } else if !isHigh {
            // A large iPhone that lies on its side.
            self = .tabs(isNarrow: false)
        } else {
            self = .columns(showsSidebar: size.width >= Self.sidebarWidth + Self.listWidth + Self.messageWidth)
        }
    }
}
