import AppKit
import ClassApp
import InventedClassApp
import SwiftUI
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct ReaderTests {
    // MARK: - Text

    @Test func bodyTextHasFontsAndLinks() throws {
        let body = MessageBody(parsing: "<p>Um <b>dois</b> <a href=\"https://example.com/a\">link</a></p>")
        guard case .text(let text)? = body.parts.first else { throw NoText() }
        let styled = BodyStyle.attributedString(for: text, size: BodyStyle.bodySize)
        #expect(styled.string == "Um dois link")
        let bold = try #require(styled.attribute(.font, at: 3, effectiveRange: nil) as? NSFont)
        #expect(bold.fontDescriptor.symbolicTraits.contains(.bold))
        #expect(styled.attribute(.link, at: 8, effectiveRange: nil) as? URL == URL(string: "https://example.com/a"))
        // The space before the link is not a part of it.
        #expect(styled.attribute(.link, at: 7, effectiveRange: nil) == nil)
    }

    @Test func bodyTextIsAsTallAsItsLines() throws {
        let words = AttributedString(String(repeating: "palavra ", count: 200))
        func height(width: CGFloat) -> CGFloat {
            NSHostingController(rootView: BodyText(text: words)).sizeThatFits(in: CGSize(width: width, height: 10000))
                .height
        }
        #expect(height(width: 300) > height(width: 600) * 1.6)
        #expect(height(width: 600) > 100)
    }

    // MARK: - Parts that are missing

    @Test func aFormAnEventAndAChargeAreMissing() async throws {
        let app = TestApp()
        await app.start()
        let message = try #require(app.model.services.library.message(key(1010))).message
        #expect(
            MissingPart.parts(of: message, messageBody: MessageBody(parsing: "<iframe></iframe>"))
                == [.known(.form), .known(.event), .known(.charge)])
        app.remove()
    }

    // MARK: - Files

    @Test func attachmentsAreSavedAndOpenWithoutAConnection() async throws {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.selection = [key(1002)]
        await window.reader.waitUntilDone()
        let detail = try #require(window.reader.detail)
        let attachments = detail.medias.compactMap { Attachment($0, owner: .message(key(1002))) }
        #expect(attachments.contains { $0.isImage } && attachments.contains { !$0.isImage })
        let file = try #require(attachments.first { !$0.isImage }).file
        let files = app.model.services.files
        let loaded = try await files.url(of: file)
        app.server.behavior.isOffline = true
        #expect(files.cachedURL(of: file) == loaded)
        #expect(loaded.lastPathComponent == file.name)
        // A drag to the Finder carries the file itself.
        let provider = window.preview.itemProvider(for: file)
        #expect(provider.registeredTypeIdentifiers.contains("com.adobe.pdf"))
        app.remove()
    }

    @Test func aPictureIsDecoded() async throws {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.selection = [key(1002)]
        await window.reader.waitUntilDone()
        let picture = try #require(
            window.reader.body.parts.compactMap { part -> BodyPicture? in
                if case .picture(let picture) = part { picture } else { nil }
            }.first)
        let url = try await app.model.services.files.url(
            of: RemoteFile(url: picture.url, name: "a.png", owner: .message(key(1002))))
        let image = try #require(await PictureDecoder.decode(url, maxPixels: 100))
        #expect(max(image.width, image.height) == 100)
        app.remove()
    }

    @Test func labelColors() {
        #expect(Color(hex: "f03e3e") != nil)
        #expect(Color(hex: "#F03E3E") != nil)
        #expect(Color(hex: "red") == nil)
        #expect(Color(hex: "+12345") == nil)
    }
}

private struct NoText: Error {}
