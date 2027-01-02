import ClassApp
import Foundation
import InventedClassApp
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// What is open stays open behind something that fills the screen, and is closed at a logout.
@MainActor @Suite(.serialized)
struct CoverTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }

    /// Covers the tabs and shows them again.
    private func coverOnce(_ window: TestWindow, show: () throws -> Void, hide: () -> Void) async throws {
        try show()
        try await until { window.cover != nil }
        // The cover slides in.
        try await Task.sleep(for: .seconds(1))
        hide()
        try await until { window.cover == nil }
        try await window.update()
    }

    @Test func aMessageStaysOpenBehindQuickLook() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.open(key(1002))
        let reading = try #require(screen.reading)
        await reading.reader.waitUntilDone()
        let owner = FileOwner.message(key(1002))
        let media = try #require(reading.reader.detail?.medias.compactMap { Attachment($0, owner: owner) }.first)
        try await coverOnce(window) { reading.preview.open(media.file) } hide: { reading.preview.shown = nil }
        #expect(reading.key == key(1002))
        window.close()
        app.remove()
    }

    @Test func aMomentStaysOpenBehindQuickLook() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.tab = .moments
        let feed = try #require(screen.momentsFeed)
        feed.refresh()
        await feed.waitUntilDone()
        screen.moments.selection = 3001
        let photo = try #require(screen.openMoment?.files(inboxID: feed.inboxID).first { !$0.isVideo })
        try await window.update()
        try await coverOnce(window) { screen.moments.preview.open(photo.file) } hide: {
            screen.moments.preview.shown = nil
        }
        #expect(screen.moments.selection == 3001)
        window.close()
        app.remove()
    }

    @Test func aMessageStaysOpenBehindACoverOfTheSystem() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        try await window.update()
        try await coverOnce(window) { window.presentCover() } hide: { window.dismissCover() }
        #expect(screen.reading?.key == key(1002))
        window.close()
        app.remove()
    }

    @Test func aLogoutClosesEverything() async throws {
        app.model.start()
        app.model.personCame()
        try await until { app.model.services.sync.lastSuccess != nil }
        await app.sync()
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        screen.isInSettings = true
        try await app.model.services.signOut()
        try await until { screen.reading?.key == nil && !screen.isInSettings }
        app.remove()
    }
}
