import AppKit
import SwiftUI

extension LocalizedStringResource.App {
    /// The name of the app, from the texts of the Info.plist, so that the name is in one catalog only.
    static var appName: LocalizedStringResource { LocalizedStringResource("CFBundleDisplayName", table: "InfoPlist") }
}

/// The item that opens the About window, which also says that the app is unofficial.
struct AboutMenuItem: View {
    var body: some View {
        Button(.App.about(name: String(localized: .App.appName)), action: Self.open)
    }

    static func open() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
        ]
        let credits = NSMutableAttributedString(string: String(localized: .App.unofficial) + "\n", attributes: attributes)
        credits.append(NSAttributedString(
            string: String(localized: .About.privacyPolicy),
            attributes: attributes.merging([.link: PrivacyPolicy.url]) { $1 }))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
