import ClassApp
import ImageIO
import TriageKit
import UniformTypeIdentifiers

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// The size of a page and of its text, in points.
nonisolated struct PageFormat: Equatable {
    var size: CGSize
    var margin: CGFloat
    var textSize: CGFloat

    var contentWidth: CGFloat { size.width - 2 * margin }
    var contentBottom: CGFloat { size.height - margin }

    /// The margins of the paper that a message is printed on.
    static let paperMargin: CGFloat = 54
    static let paperTextSize: CGFloat = 11.5

    static var pdf: PageFormat {
        PageFormat(size: PageDrawing.paperSize, margin: paperMargin, textSize: paperTextSize)
    }

    /// The part of a printed page inside the margins. It has none of its own.
    static func inside(width: CGFloat, height: CGFloat) -> PageFormat {
        PageFormat(
            size: CGSize(width: width.rounded(.down), height: height.rounded(.down)), margin: 0, textSize: paperTextSize)
    }

    /// The shape of a phone screen, because pictures are mostly read there.
    static let picture = PageFormat(size: CGSize(width: 540, height: 960), margin: 32, textSize: 16)
    /// How many pixels a picture has per point.
    static let pictureScale: CGFloat = 2
}

/// A message on pages, for printing, for PDF files and for pictures.
///
/// It is always dark on white, whatever the look of the app. Text is split between its lines. Pictures are
/// never split.
///
/// It is not bound to the main actor, because an iPhone draws printed pages on other threads.
nonisolated final class MessagePages {
    private enum Item {
        case text(TextBlock, NSRange, CGPoint)
        case picture(CGImage, CGRect)
        case rule(CGFloat)
    }

    private struct Page {
        var items: [Item] = []
        /// How far down the content reaches.
        var bottom: CGFloat
    }

    let format: PageFormat
    private var pages: [Page] = []
    private let title: String
    private var gap: CGFloat { format.textSize * 0.8 }

    private static let secondary = PlatformColor(white: 0.3, alpha: 1)
    private static let link = PlatformColor(srgbRed: 0.08, green: 0.4, blue: 0.75, alpha: 1)

    @MainActor convenience init(_ document: MessageDocument, format: PageFormat) {
        self.init(document, format: format, words: .app)
    }

    init(_ document: MessageDocument, format: PageFormat, words: SharedMessage.Words) {
        self.format = format
        title = document.message.title
        startPage()
        let message = document.message
        add(styled(message.sender, isBold: true))
        add(styled(message.date.map(words.date) ?? "", scale: 0.9, color: Self.secondary), space: 1)
        add(styled(message.title, scale: 1.45, isBold: true))
        addRule()

        for part in message.body.parts {
            switch part {
            case .text(let text):
                add(BodyStyle.attributedString(for: text, size: format.textSize, color: .black, linkColor: Self.link))
            case .picture(let picture):
                if let image = document.pictures[picture.url] { add(image) }
            }
        }
        for report in message.reports { add(report) }
        // Before the attached images, or one that fills a page would leave these lines alone on the last one.
        let footer = message.footer(words, showsImages: true, lacksImages: document.lacksImages)
        for (index, line) in footer.enumerated() {
            add(styled(line, scale: 0.9, color: Self.secondary), space: index == 0 ? 2 * gap : gap / 2)
        }
        for image in document.images { add(image) }
    }

    var count: Int { pages.count }

    // MARK: - Layout

    private func startPage() { pages.append(Page(bottom: format.margin)) }

    /// Where the next item starts, `space` below the last one.
    private func top(after space: CGFloat) -> CGFloat {
        let page = pages[pages.count - 1]
        return page.items.isEmpty ? format.margin : page.bottom + space
    }

    private func place(_ item: Item, bottom: CGFloat) {
        pages[pages.count - 1].items.append(item)
        pages[pages.count - 1].bottom = bottom
    }

    private func styled(
        _ text: String, scale: CGFloat = 1, isBold: Bool = false, color: PlatformColor = .black
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        return NSAttributedString(
            string: text,
            attributes: [
                .font: PlatformFont.systemFont(ofSize: format.textSize * scale, weight: isBold ? .semibold : .regular),
                .foregroundColor: color, .paragraphStyle: paragraph,
            ])
    }

    /// Adds a text below the last item. With `following`, it only stays on this page when so much more fits.
    private func add(_ text: NSAttributedString, space: CGFloat? = nil, following: CGFloat = 0) {
        if text.string.allSatisfy(\.isWhitespace) { return }
        let block = TextBlock(text, width: format.contentWidth, textSize: format.textSize)
        var isFirst = true
        var next = 0
        while next < block.lines.count {
            // An empty line has no use at the start of a page.
            if !isFirst, pages[pages.count - 1].items.isEmpty, block.lines[next].isBlank {
                next += 1
                continue
            }
            let y = top(after: isFirst ? space ?? gap : 0)
            let start = block.lines[next].frame.minY
            let room = format.contentBottom - y - (isFirst ? following : 0)
            var end = next
            while end < block.lines.count, block.lines[end].frame.maxY - start <= room { end += 1 }
            if end == next {
                if !pages[pages.count - 1].items.isEmpty {
                    startPage()
                    continue
                }
                // A line that is taller than a page is cut, not left out.
                end += 1
            }
            // A heading goes to the next page together with its text.
            if end < block.lines.count, let content = block.lines[next..<end].lastIndex(where: { !$0.staysWithNext }) {
                end = content + 1
            }
            let last = block.lines[end - 1]
            let glyphs = NSUnionRange(block.lines[next].glyphs, last.glyphs)
            place(
                .text(block, glyphs, CGPoint(x: format.margin, y: y - start)), bottom: y + last.frame.maxY - start)
            next = end
            isFirst = false
            if next < block.lines.count { startPage() }
        }
    }

    private func add(_ report: Report) {
        // The name of a report never stands alone at the end of a page.
        add(styled(report.name, scale: 1.1, isBold: true), space: 2 * gap, following: format.textSize * 2.5)
        for result in report.results {
            let row = NSMutableAttributedString(attributedString: styled(result.name, isBold: true))
            row.append(styled(": " + result.displayValue))
            add(row, space: gap / 2)
        }
    }

    private func add(_ image: CGImage) {
        // It fits on a page, and is never larger than one point per pixel.
        let size = CGSize(width: image.width, height: image.height)
        let scale = min(1, format.contentWidth / size.width, (format.contentBottom - format.margin) / size.height)
        let width = size.width * scale
        let height = size.height * scale
        if top(after: gap) + height > format.contentBottom + 0.5, !pages[pages.count - 1].items.isEmpty { startPage() }
        let y = top(after: gap)
        place(.picture(image, CGRect(x: format.margin, y: y, width: width, height: height)), bottom: y + height)
    }

    private func addRule() {
        let y = top(after: gap)
        if y < format.contentBottom { place(.rule(y), bottom: y) }
    }

    // MARK: - Drawing

    /// Draws a page into the current graphics context, which must be flipped.
    func draw(_ index: Int, at origin: CGPoint = .zero) {
        for item in pages[index].items {
            switch item {
            case .text(let block, let glyphs, let point):
                block.manager.drawGlyphs(
                    forGlyphRange: glyphs, at: CGPoint(x: origin.x + point.x, y: origin.y + point.y))
            case .picture(let image, let frame):
                PageDrawing.draw(image, in: frame.offsetBy(dx: origin.x, dy: origin.y))
            case .rule(let y):
                PageDrawing.fill(
                    CGRect(x: origin.x + format.margin, y: origin.y + y, width: format.contentWidth, height: 0.75),
                    with: PlatformColor(white: 0.75, alpha: 1))
            }
        }
    }

    /// Draws a page into a context whose origin is at the bottom left.
    private func draw(_ index: Int, in context: CGContext, height: CGFloat) {
        context.saveGState()
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)
        PageDrawing.draw(in: context) { draw(index) }
        context.restoreGState()
    }

    /// The pages as one PDF file.
    func pdf() -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: format.size)
        let info = [kCGPDFContextTitle: title] as CFDictionary
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, info)
        else { return Data() }
        for index in pages.indices {
            context.beginPDFPage(nil)
            draw(index, in: context, height: format.size.height)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// Each page as a JPEG picture, as tall as its content.
    func pictures(scale: CGFloat = PageFormat.pictureScale) -> [Data] {
        pages.indices.compactMap { index in
            let height = min((pages[index].bottom + format.margin).rounded(.up), format.size.height)
            guard
                let context = CGContext(
                    data: nil, width: Int(format.size.width * scale), height: Int(height * scale), bitsPerComponent: 8,
                    bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return nil }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
            context.scaleBy(x: scale, y: scale)
            draw(index, in: context, height: height)
            let data = NSMutableData()
            guard let image = context.makeImage(),
                let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(
                destination, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
            return CGImageDestinationFinalize(destination) ? data as Data : nil
        }
    }
}

/// A text that is laid out in one long column.
private nonisolated final class TextBlock {
    struct Line {
        var glyphs: NSRange
        var frame: CGRect
        var isBlank: Bool
        /// An empty line or a heading, which is of no use at the end of a page.
        var staysWithNext: Bool
    }

    let manager = NSLayoutManager()
    /// The layout manager does not keep it.
    private let storage: NSTextStorage
    private(set) var lines: [Line] = []

    init(_ text: NSAttributedString, width: CGFloat, textSize: CGFloat) {
        storage = NSTextStorage(attributedString: text)
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        let string = storage.string as NSString
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { frame, _, _, glyphs, _ in
            let characters = self.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            let isBlank = string.substring(with: characters).allSatisfy(\.isWhitespace)
            let font = self.storage.attribute(.font, at: characters.location, effectiveRange: nil) as? PlatformFont
            let isHeading = (font?.pointSize ?? 0) > textSize
            self.lines.append(
                Line(glyphs: glyphs, frame: frame, isBlank: isBlank, staysWithNext: isBlank || isHeading))
        }
        while lines.last?.isBlank == true { lines.removeLast() }
    }
}
