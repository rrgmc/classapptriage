import Foundation
import InventedClassApp
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// The layout follows the size of the window.
@MainActor
struct ArrangementTests {
    @Test(arguments: [
        // An iPhone, and a large one that lies on its side.
        (CGSize(width: 402, height: 874), false, true, Arrangement.tabs(isNarrow: true)),
        (CGSize(width: 932, height: 430), true, false, .tabs(isNarrow: false)),
        // An iPad in portrait and in landscape, and the smallest one in portrait.
        (CGSize(width: 768, height: 1024), true, true, .columns(showsSidebar: false)),
        (CGSize(width: 1024, height: 768), true, true, .columns(showsSidebar: true)),
        (CGSize(width: 744, height: 1133), true, true, .columns(showsSidebar: false)),
        // Two thirds and a half of an iPad: the message would lie below the list.
        (CGSize(width: 678, height: 768), true, true, .tabs(isNarrow: true)),
        (CGSize(width: 507, height: 768), false, true, .tabs(isNarrow: true)),
    ])
    func followsTheWindow(size: CGSize, isWide: Bool, isHigh: Bool, expected: Arrangement) {
        #expect(Arrangement(size: size, isWide: isWide, isHigh: isHigh) == expected)
    }
}

@MainActor private func isTablet() -> Bool { UIDevice.current.userInterfaceIdiom == .pad }

/// The columns of a window that is as large as an iPad.
@MainActor @Suite(.serialized)
struct ColumnsTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }

    @Test func theSidebarChoosesTheMailboxAndTheInbox() async throws {
        await app.start()
        let inboxes = InventedContent.inboxIDs
        #expect(SidebarItem(screen) == .mailbox(Mailbox(inboxID: inboxes[0], kind: .important)))
        for item in [
            SidebarItem.mailbox(Mailbox(inboxID: inboxes[1], kind: .routine)), .search,
            .mailbox(Mailbox(inboxID: inboxes[0], kind: .moments)),
        ] {
            item.show(in: screen)
            #expect(SidebarItem(screen) == item)
            // The search looks at the inbox that was shown.
            if item == .search { #expect(screen.inboxID == inboxes[1]) }
        }
        app.remove()
    }

    @Test(arguments: [TestWindow.Width.tablet, .tabletLandscape])
    func theListAndTheMessageAreSideBySide(width: TestWindow.Width) async throws {
        await app.start()
        let window = try TestWindow(app, width)
        try await until { !window.lists.isEmpty }
        let message = try #require(screen.messages(in: .important).first)
        screen.open(message.key)
        await screen.reading?.reader.waitUntilDone()
        try await until { window.message != nil }
        let list = try #require(window.list)
        let content = try #require(window.message)
        let right = list.convert(list.bounds, to: nil).maxX
        #expect(content.convert(content.bounds, to: nil).minX >= right - 1)
        // What an iPhone does in so large a window depends on its system.
        if isTablet() { #expect(window.lists.count == (width == .tabletLandscape ? 2 : 1)) }
        window.close()
        app.remove()
    }

    @Test func aNarrowPartOfTheScreenShowsOneThing() async throws {
        await app.start()
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        let window = try TestWindow(app, .tabletShared)
        try await until { window.message != nil }
        #expect(window.list == nil)
        window.close()
        app.remove()
    }

    @Test func whatIsOpenStaysOpenWhenTheWindowChanges() async throws {
        await app.start()
        let window = try TestWindow(app, .tabletLandscape)
        screen.tab = .routine
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        screen.isInSettings = true
        try await until { window.sheet != nil }
        for width in [TestWindow.Width.tabletShared, .tablet, .narrow, .wide, .tabletLandscape] {
            window.resize(width)
            try await window.update()
            try await Task.sleep(for: .milliseconds(300))
            #expect(screen.reading?.key == key(1002))
            #expect(screen.isInSettings && window.sheet != nil)
        }
        window.close()
        app.remove()
    }
}
