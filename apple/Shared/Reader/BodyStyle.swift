import Foundation
import TriageKit

#if os(macOS)
    import AppKit

    typealias PlatformFont = NSFont
    typealias PlatformColor = NSColor
#else
    import UIKit

    typealias PlatformFont = UIFont
    typealias PlatformColor = UIColor
#endif

/// Gives the text of a message the fonts and the indents of the system.
nonisolated enum BodyStyle {
    /// A `linkColor` is only needed where no text view chooses the color of the links.
    static func attributedString(
        for text: AttributedString, size: CGFloat, color: PlatformColor = .bodyText, linkColor: PlatformColor? = nil
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for run in text.runs {
            let part = String(text[run.range].characters)
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font(for: run, bodySize: size), .foregroundColor: color,
                .paragraphStyle: paragraphStyle(
                    indent: run[BodyAttributes.Indent.self] ?? 0, hangs: hangs(part), bodySize: size),
            ]
            if run.inlinePresentationIntent?.contains(.strikethrough) == true {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if run[BodyAttributes.Underlined.self] == true {
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if let link = run.link {
                attributes[.link] = link
                #if os(macOS)
                    // The text of a link can say something else than where it leads. On an iPhone, a long press
                    // shows the address.
                    attributes[.toolTip] = link.absoluteString
                #endif
                if let linkColor { attributes[.foregroundColor] = linkColor }
            }
            result.append(NSAttributedString(string: part, attributes: attributes))
        }
        return result
    }

    private static func font(for run: AttributedString.Runs.Run, bodySize: CGFloat) -> PlatformFont {
        let intent = run.inlinePresentationIntent ?? []
        let level = run[BodyAttributes.HeadingLevel.self]
        let size = level.map { bodySize + CGFloat(max(0, 4 - $0)) * headingStep(bodySize: bodySize) } ?? bodySize
        let isBold = level != nil || intent.contains(.stronglyEmphasized)
        let font =
            intent.contains(.code)
            ? PlatformFont.monospacedSystemFont(ofSize: size, weight: isBold ? .bold : .regular)
            : PlatformFont.systemFont(ofSize: size, weight: isBold ? .semibold : .regular)
        return intent.contains(.emphasized) ? font.italic : font
    }

    /// The first part of a paragraph decides how its lines start.
    private static func paragraphStyle(indent: Int, hangs: Bool, bodySize: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        if indent > 0 {
            let width = indentWidth(bodySize: bodySize)
            let start = width * CGFloat(indent - 1) + 6
            style.firstLineHeadIndent = start
            // The lines of an item start after its marker.
            style.headIndent = hangs ? start + width : start
            style.tabStops = [NSTextTab(textAlignment: .left, location: start + width)]
        }
        return style
    }

    // The size of the text on an iPhone can be three times that of another one. Everything else follows it.
    #if os(macOS)
        static let bodySize = NSFont.preferredFont(forTextStyle: .body).pointSize + 1

        private static func headingStep(bodySize: CGFloat) -> CGFloat { 2 }
        private static func indentWidth(bodySize: CGFloat) -> CGFloat { 22 }
        private static func hangs(_ part: String) -> Bool { true }
    #else
        private static func headingStep(bodySize: CGFloat) -> CGFloat { bodySize * 0.12 }
        private static func indentWidth(bodySize: CGFloat) -> CGFloat { bodySize * 1.4 }
        /// A list item has a tab after its marker. A quotation has no marker, so all its lines start at the same place.
        private static func hangs(_ part: String) -> Bool { part.contains("\t") }
    #endif
}

#if os(macOS)
    extension NSColor {
        nonisolated static var bodyText: NSColor { .labelColor }
    }

    extension NSFont {
        nonisolated fileprivate var italic: NSFont { NSFontManager.shared.convert(self, toHaveTrait: .italicFontMask) }
    }
#else
    extension UIColor {
        nonisolated static var bodyText: UIColor { .label }
    }

    extension UIFont {
        nonisolated fileprivate var italic: UIFont {
            let traits = fontDescriptor.symbolicTraits.union(.traitItalic)
            return fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: pointSize) } ?? self
        }
    }
#endif
