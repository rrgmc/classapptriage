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
        let credits = NSAttributedString(
            string: String(localized: .App.unofficial),
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
            ])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
