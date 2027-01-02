import AppKit
import Testing

@testable import ClassAppTriageMac

/// The menus of the running app. Several features add to them, so this finds a shortcut that is used twice.
@MainActor
struct MenuBarTests {
    private struct Item {
        var menu: String
        var title: String
        var shortcut: String
        var isOfTheSystem: Bool
    }

    private func items() async throws -> [Item] {
        for _ in 0..<100 where (NSApp.mainMenu?.items.count ?? 0) < 6 { try await Task.sleep(for: .milliseconds(50)) }
        let menus = try #require(NSApp.mainMenu).items.compactMap(\.submenu)
        var result: [Item] = []
        func add(_ menu: NSMenu, to name: String) {
            menu.delegate?.menuNeedsUpdate?(menu)
            menu.update()
            for item in menu.items where !item.isSeparatorItem {
                let shortcut = item.keyEquivalent.isEmpty
                    ? "" : "\(item.keyEquivalentModifierMask.rawValue) \(item.keyEquivalent)"
                result.append(
                    Item(
                        menu: name, title: item.title, shortcut: shortcut,
                        isOfTheSystem: item.keyEquivalentModifierMask.contains(.function)))
                if let submenu = item.submenu, item.title != "Services" { add(submenu, to: name) }
            }
        }
        for menu in menus { add(menu, to: menu.title) }
        return result
    }

    @Test func everyShortcutIsUsedOnce() async throws {
        // The system adds the items with the Globe key. macOS 26 lists one of them twice.
        let shortcuts = try await items().filter { !$0.shortcut.isEmpty && !$0.isOfTheSystem }
        #expect(!shortcuts.isEmpty)
        let repeated = Dictionary(grouping: shortcuts, by: \.shortcut).values.filter { $0.count > 1 }
        #expect(repeated.isEmpty, "\(repeated.map { $0.map(\.title) })")
    }

    @Test func theMenusHaveTheCommands() async throws {
        let items = try await items()
        let titles = Set(items.map(\.title))
        let name = String(localized: .App.appName)
        let expected: [LocalizedStringResource] = [
            .Sync.syncNow, .Account.menuLogOut, .Account.menuSignIn, .Mailboxes.important, .Mailboxes.routine,
            .Actions.markRead, .Actions.markUnread, .Actions.delete, .Actions.markAllRead, .Actions.deleteAll,
            .Messages.loadOlder, .App.about(name: name), .App.help(name: name), .Reader.quickLookAttachment, .Reader.openInWeb, .Rules.newFromMessage,
            .Search.find, .Mailboxes.moments, .Moments.like, .Moments.playVideo, .Sharing.share, .Sharing.asText,
            .Sharing.copyText, .Printing.exportPDF, .Printing.print,
            .About.privacyPolicy, .About.licenses,
        ]
        for title in expected { #expect(titles.contains(String(localized: title))) }
    }
}
