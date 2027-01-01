#if DEBUG
    import AppKit
    import ClassAppTriage
    import InventedClassApp
    import QuickLookUI
    import ScreenCaptureKit
    import SwiftUI
    import TriageKit

    /// Takes a picture of one of the app's own windows, writes it to the standard output as PNG, and quits.
    /// An app may take pictures of its own windows without a permission of the system.
    enum PictureMode {
        static let isOn = InventedMode.isOn && InventedMode.has("--picture")

        static func run(_ app: AppModel) async {
            if InventedMode.has("--demo") {
                // The demo starts the same way as from the sign-in, and then this runs for it.
                if app.exitDemo == nil { return AppHost.shared.startDemo() }
            }
            if InventedMode.has("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
            guard var window = await window(where: { $0.identifier?.rawValue.contains(AppModel.mainWindowID) == true })
            else { return finish("The main window did not open") }
            let size = (InventedMode.value(of: "--size") ?? "1100x700").split(separator: "x").compactMap { Double($0) }
            if size.count == 2 { window.setContentSize(NSSize(width: size[0], height: size[1])) }
            // Out of the way of the person who works on this Mac.
            window.orderBack(nil)

            await app.services.sync.waitUntilDone()
            await app.services.library.reload()
            app.window.followLibrary()
            await prepare(app)
            await changeMomentsAndPolls(app)
            if let data = try? await export(app) {
                FileHandle.standardOutput.write(data)
                return finish(nil)
            }
            await click(in: window)
            if let title = InventedMode.value(of: "--settings") {
                guard let settings = await openSettings(pane: title) else { return finish("The settings did not open") }
                window = settings
            }
            if InventedMode.has("--about") {
                let before = Set(NSApp.windows.map(\.windowNumber))
                AboutMenuItem.open()
                guard let about = await self.window(where: { !before.contains($0.windowNumber) }) else {
                    return finish("The About window did not open")
                }
                window = about
            }
            if InventedMode.has("--licenses") {
                NSApp.mainMenu?.items.last?.submenu?.items.first { $0.title == String(localized: .About.licenses) }
                    .map { _ = NSApp.sendAction($0.action!, to: $0.target, from: $0) }
                guard let licenses = await self.window(where: { $0.identifier?.rawValue.contains(LicensesWindow.id) == true })
                else { return finish("The licenses did not open") }
                window = licenses
            }
            if InventedMode.has("--quick-look") {
                guard let file = app.window.preview.target else { return finish("The message has no attachment") }
                app.window.preview.toggle(file)
                guard let panel = await self.window(where: { $0 is QLPreviewPanel }) else {
                    return finish("Quick Look did not open")
                }
                window = panel
            }
            try? await Task.sleep(for: .seconds(InventedMode.value(of: "--wait").flatMap(Double.init) ?? 1.5))
            if InventedMode.has("--active") { await QuietWindows.lookActive(window) }
            do {
                FileHandle.standardOutput.write(try await picture(of: window))
                finish(nil)
            } catch {
                finish("The picture failed: \(error)")
            }
        }

        private static func prepare(_ app: AppModel) async {
            if let login = InventedMode.value(of: "--sign-in") {
                await app.services.account.signIn(login: login, password: InventedMode.value(of: "--password") ?? "x")
            }
            if InventedMode.has("--later-offline") {
                InventedMode.server.behavior.isOffline = true
                app.services.sync.sync()
                await app.services.sync.waitUntilDone()
            }
            if InventedMode.has("--later-expired") {
                InventedMode.server.behavior.isSessionExpired = true
                app.services.sync.sync()
                await app.services.sync.waitUntilDone()
            }
            let inbox = InventedMode.value(of: "--inbox").flatMap { Int($0) } 
                ?? AppHost.shared.demo?.inboxID ?? InventedContent.inboxIDs[0]
            let kind = InventedMode.value(of: "--mailbox").flatMap(MailboxKind.init(rawValue:))
            if app.services.library.inbox(inbox) != nil {
                app.window.mailbox = Mailbox(inboxID: inbox, kind: kind ?? .important)
            }
            if let ids = InventedMode.value(of: "--message")?.split(separator: ",").compactMap({ Int($0) }) {
                if ids.count == 1 { app.window.open(MessageKey(inboxID: inbox, messageID: ids[0])) } else {
                    app.window.selection = Set(ids.map { MessageKey(inboxID: inbox, messageID: $0) })
                }
                await app.window.reader.waitUntilDone()
            }
            await loadMomentsAndPolls(app)
            await prepareActions(app)
            if let query = InventedMode.value(of: "--search") {
                app.window.search.isPresented = true
                app.window.search.query = query
                if InventedMode.has("--search-mailbox") { app.window.search.scope = .mailbox }
            }
            if InventedMode.has("--new-rule") { app.window.makeRule(from: app.window.selection) }
            if InventedMode.has("--edit-rule") {
                app.rules.draft = app.rules.editor.rules(in: .routine).last.map { RuleDraft($0.rule, id: $0.id) }
            }
            if InventedMode.has("--renew") { app.window.isSigningIn = true }
        }

        private static func openSettings(pane: String) async -> NSWindow? {
            guard let menu = NSApp.mainMenu?.items.first?.submenu,
                let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," })
            else { return nil }
            let before = Set(NSApp.windows.map(\.windowNumber))
            menu.performActionForItem(at: index)
            let window = await window { !before.contains($0.windowNumber) && $0.toolbar != nil }
            let items = window?.toolbar?.items ?? []
            if let position = Int(pane), items.indices.contains(position) {
                window?.toolbar?.selectedItemIdentifier = items[position].itemIdentifier
                if let action = items[position].action { NSApp.sendAction(action, to: items[position].target, from: items[position]) }
            }
            return window
        }

        /// Waits for a window to open.
        private static func window(where matches: (NSWindow) -> Bool) async -> NSWindow? {
            for _ in 0..<100 {
                if let window = NSApp.windows.first(where: { $0.isVisible && matches($0) }) { return window }
                try? await Task.sleep(for: .milliseconds(50))
            }
            return nil
        }

        private struct Missing: Error {}

        private static func picture(of window: NSWindow) async throws -> Data {
            await QuietWindows.prepareForPicture(window)
            let content = try await SCShareableContent.currentProcess
            guard let shared = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
                throw Missing()
            }
            let configuration = SCStreamConfiguration()
            let scale = 2.0
            configuration.width = Int(shared.frame.width * scale)
            configuration.height = Int(shared.frame.height * scale)
            configuration.showsCursor = false
            configuration.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: shared), configuration: configuration)
            guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                throw Missing()
            }
            return data
        }

        private static func finish(_ problem: String?) {
            if let problem { FileHandle.standardError.write(Data("\(problem)\n".utf8)) }
            exit(problem == nil ? 0 : 1)
        }
    }
#endif
