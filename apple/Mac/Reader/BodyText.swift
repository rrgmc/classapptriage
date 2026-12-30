import AppKit
import SwiftUI
import TriageKit

/// A part of a message's text. It is a text view of the system, because a SwiftUI `Text` has no indented
/// lists and offers less for selected text, such as Look Up and the Services menu.
struct BodyText: NSViewRepresentable {
    let text: AttributedString

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        let styled = BodyStyle.attributedString(for: text)
        if view.textStorage?.isEqual(to: styled) != true { view.textStorage?.setAttributedString(styled) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSTextView, context: Context) -> CGSize? {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 600, height: 0)).width
        guard width > 0, width.isFinite, let layout = view.textLayoutManager, let container = view.textContainer
        else { return nil }
        if container.size.width != width { container.size = CGSize(width: width, height: 0) }
        layout.ensureLayout(for: layout.documentRange)
        return CGSize(width: width, height: layout.usageBoundsForTextContainer.maxY.rounded(.up))
    }
}

/// Gives the text of a message the fonts and the indents of the system.
enum BodyStyle {
    static let bodySize = NSFont.preferredFont(forTextStyle: .body).pointSize + 1
    private static let indentWidth: CGFloat = 22

    /// A `linkColor` is only needed where no text view chooses the color of the links.
    static func attributedString(
        for text: AttributedString, size: CGFloat = bodySize, color: NSColor = .labelColor, linkColor: NSColor? = nil
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for run in text.runs {
            let part = String(text[run.range].characters)
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font(for: run, bodySize: size), .foregroundColor: color,
                .paragraphStyle: paragraphStyle(indent: run[BodyAttributes.Indent.self] ?? 0),
            ]
            if run.inlinePresentationIntent?.contains(.strikethrough) == true {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if run[BodyAttributes.Underlined.self] == true {
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if let link = run.link {
                attributes[.link] = link
                // The text of a link can say something else than where it leads.
                attributes[.toolTip] = link.absoluteString
                if let linkColor { attributes[.foregroundColor] = linkColor }
            }
            result.append(NSAttributedString(string: part, attributes: attributes))
        }
        return result
    }

    private static func font(for run: AttributedString.Runs.Run, bodySize: CGFloat) -> NSFont {
        let intent = run.inlinePresentationIntent ?? []
        let level = run[BodyAttributes.HeadingLevel.self]
        let size = level.map { bodySize + CGFloat(max(0, 4 - $0) * 2) } ?? bodySize
        let isBold = level != nil || intent.contains(.stronglyEmphasized)
        var font =
            intent.contains(.code)
            ? NSFont.monospacedSystemFont(ofSize: size, weight: isBold ? .bold : .regular)
            : NSFont.systemFont(ofSize: size, weight: isBold ? .semibold : .regular)
        if intent.contains(.emphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
        return font
    }

    private static func paragraphStyle(indent: Int) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        if indent > 0 {
            let start = indentWidth * CGFloat(indent - 1) + 6
            style.firstLineHeadIndent = start
            // The lines of an item start after its marker.
            style.headIndent = start + indentWidth
            style.tabStops = [NSTextTab(textAlignment: .left, location: start + indentWidth)]
        }
        return style
    }
}
