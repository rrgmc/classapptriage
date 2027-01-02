import SwiftUI
import TriageKit
import UIKit

/// The item that prints the open message, in its menu.
struct PrintButton: View {
    let screen: MainScreenModel
    let message: ListedMessage

    var body: some View {
        Button(.Printing.print, systemImage: "printer") { screen.sharing.print(message) }
            .disabled(!screen.shows(message.key) || screen.sharing.isWorking)
    }
}

/// Opens the print dialog of the system.
enum MessagePrinting {
    static func present(_ document: MessageDocument) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = document.fileName
        controller.printInfo = info
        controller.printPageRenderer = MessagePageRenderer(document, words: .app)
        controller.present(animated: true)
    }
}

/// Lays a message out for the paper that the print dialog chooses. The system calls it on other threads than the main
/// one.
nonisolated class MessagePageRenderer: UIPrintPageRenderer {
    private let document: MessageDocument
    private let words: SharedMessage.Words
    private let lock = NSLock()
    private var pages: MessagePages?

    init(_ document: MessageDocument, words: SharedMessage.Words) {
        self.document = document
        self.words = words
        super.init()
    }

    /// The part of the paper inside the margins. A printer can need wider ones.
    private var content: CGRect {
        let paper = paperRect.width > 0 ? paperRect : CGRect(origin: .zero, size: PageDrawing.paperSize)
        let inside = paper.insetBy(dx: PageFormat.paperMargin, dy: PageFormat.paperMargin)
        let printable = printableRect.width > 0 ? inside.intersection(printableRect) : inside
        return printable.isEmpty ? inside : printable
    }

    /// The system asks this again when the person chooses another paper.
    override var numberOfPages: Int { withPages { pages, _ in pages.count } }

    override func drawPage(at index: Int, in printableRect: CGRect) {
        withPages { pages, origin in
            if index < pages.count { pages.draw(index, at: origin) }
        }
    }

    private func withPages<Result>(_ use: (MessagePages, CGPoint) -> Result) -> Result {
        lock.withLock {
            let content = content
            let format = PageFormat.inside(width: content.width, height: content.height)
            if pages?.format != format { pages = MessagePages(document, format: format, words: words) }
            return use(pages!, content.origin)
        }
    }
}
