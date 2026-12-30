import AppKit
import SwiftUI
import TriageKit

/// The items for printing and for a PDF, in the File menu.
struct PrintMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        let message = window?.sharedMessage
        Button(.Printing.exportPDF) { if let window, let message { window.sharing.exportPDF(message) } }
            .disabled(message == nil)
        Divider()
        Button(.Printing.print) { if let window, let message { window.sharing.print(message) } }
            .keyboardShortcut("p")
            .disabled(message == nil)
    }
}

/// Lays a message out for the paper that the print dialog chooses.
final class MessagePrintView: NSView {
    private let document: MessageDocument
    private var pages: MessagePages

    /// The margins of the paper, which the print dialog does not offer.
    static let margin: CGFloat = 54

    init(_ document: MessageDocument) {
        self.document = document
        pages = MessagePages(document, format: Self.format(for: .shared))
        super.init(frame: .zero)
        follow(pages.format)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The part of the paper inside the margins. The page itself has none.
    private static func format(for info: NSPrintInfo) -> PageFormat {
        let scale = max(info.scalingFactor, 0.1)
        return PageFormat(
            size: CGSize(
                width: ((info.paperSize.width - info.leftMargin - info.rightMargin) / scale).rounded(.down),
                height: ((info.paperSize.height - info.topMargin - info.bottomMargin) / scale).rounded(.down)),
            margin: 0, textSize: 11.5)
    }

    private func follow(_ format: PageFormat) {
        if format != pages.format { pages = MessagePages(document, format: format) }
        setFrameSize(CGSize(width: format.size.width, height: format.size.height * CGFloat(pages.count)))
    }

    /// The system asks this again when the person chooses another paper, direction or size.
    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        follow(Self.format(for: NSPrintOperation.current?.printInfo ?? .shared))
        range.pointee = NSRange(location: 1, length: pages.count)
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        let size = pages.format.size
        return NSRect(x: 0, y: size.height * CGFloat(page - 1), width: size.width, height: size.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        for index in 0..<pages.count {
            let frame = rectForPage(index + 1)
            if frame.intersects(dirtyRect.insetBy(dx: 0, dy: 0.5)) { pages.draw(index, at: frame.origin) }
        }
    }

    /// An operation that prints the message, or writes it to a file when `info` says so.
    static func operation(for document: MessageDocument, info: NSPrintInfo = .shared) -> NSPrintOperation {
        let info = info.copy() as? NSPrintInfo ?? info
        info.leftMargin = margin
        info.rightMargin = margin
        info.topMargin = margin
        info.bottomMargin = margin
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let operation = NSPrintOperation(view: MessagePrintView(document), printInfo: info)
        operation.jobTitle = document.fileName
        operation.printPanel.options.formUnion([.showsPaperSize, .showsOrientation, .showsScaling])
        return operation
    }
}
