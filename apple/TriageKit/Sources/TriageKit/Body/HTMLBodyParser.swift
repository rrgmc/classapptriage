import Foundation

/// Turns the HTML of a message into text and pictures.
///
/// It reads the elements that the editor of ClassApp writes and forgives mistakes, as browsers do. The
/// system's own conversion is not used: it needs the main thread, loads addresses from the network by
/// itself, and loses the place of the pictures.
struct HTMLBodyParser {
    static func parse(_ html: String) -> MessageBody {
        var parser = HTMLBodyParser()
        var tokenizer = HTMLTokenizer(html)
        while let token = tokenizer.next() {
            switch token {
            case .text(let text): parser.add(text)
            case .start(let tag): parser.open(tag, in: &tokenizer)
            case .end(let name): parser.close(name)
            }
        }
        parser.finishText()
        return MessageBody(parts: parser.parts, hasUnknownObjects: parser.hasUnknownObjects)
    }

    // MARK: - State

    private struct Style: Equatable {
        var intent: InlinePresentationIntent = []
        var underlined = false
        var heading: Int?
        var link: URL?
        var indent = 0
        var keepsSpaces = false
    }

    private struct OpenElement {
        var name: String
        /// The style to go back to.
        var outer: Style
        /// The number of the last item of an `<ol>`.
        var counter: Int?
    }

    private var parts: [MessageBody.Part] = []
    private var hasUnknownObjects = false
    private var text = AttributedString()
    private var style = Style()
    private var elements: [OpenElement] = []

    /// Line breaks to add before the next character.
    private var breaks = 0
    /// The style where a space was read that is not written yet.
    private var pendingSpace: Style?
    private var isAtLineStart = true

    // MARK: - Text

    private mutating func add(_ string: String) {
        var run = ""
        for character in string where character != "\u{FFFC}" {
            // A no-break space is not one of these, so it stays.
            let isSpace = character.unicodeScalars.allSatisfy { [" ", "\t", "\n", "\r", "\u{0C}"].contains($0) }
            if isSpace, !style.keepsSpaces {
                if pendingSpace == nil { pendingSpace = style }
                continue
            }
            if breaks > 0 {
                append(run)
                run = ""
                startLine()
            }
            if let space = pendingSpace {
                pendingSpace = nil
                if space == style, !isAtLineStart {
                    run.append(" ")
                } else if !isAtLineStart {
                    // A space next to a link or underlined words belongs to neither.
                    let current = style
                    if space.link != current.link { style.link = nil }
                    if space.underlined != current.underlined { style.underlined = false }
                    append(" ")
                    style = current
                }
            }
            run.append(character)
            isAtLineStart = false
        }
        append(run)
    }

    private mutating func append(_ string: String) {
        if string.isEmpty { return }
        var run = AttributedString(string)
        if !style.intent.isEmpty { run.inlinePresentationIntent = style.intent }
        if let link = style.link { run.link = link }
        if style.underlined { run[BodyAttributes.Underlined.self] = true }
        if let heading = style.heading { run[BodyAttributes.HeadingLevel.self] = heading }
        if style.indent > 0 { run[BodyAttributes.Indent.self] = style.indent }
        text += run
    }

    /// Ends the line, if something is on it. A paragraph also leaves an empty line, but not in a list.
    private mutating func breakLine(isParagraph: Bool = false) {
        pendingSpace = nil
        if isAtLineStart, breaks == 0 { return }
        breaks = max(breaks, isParagraph && !elements.contains { $0.name == "li" } ? 2 : 1)
    }

    private mutating func startLine() {
        if !text.characters.isEmpty { text += AttributedString(String(repeating: "\n", count: min(breaks, 2))) }
        breaks = 0
        pendingSpace = nil
        isAtLineStart = true
    }

    private mutating func finishText() {
        while let last = text.characters.last, last.isWhitespace { text.characters.removeLast() }
        while let first = text.characters.first, first.isWhitespace { text.characters.removeFirst() }
        if !text.characters.isEmpty { parts.append(.text(text.withDetectedLinks())) }
        text = AttributedString()
        breaks = 0
        pendingSpace = nil
        isAtLineStart = true
    }

    // MARK: - Elements

    private static let paragraphs: Set<String> = ["p", "ul", "ol", "blockquote", "pre", "table", "dl", "figure"]
    private static let lines: Set<String> = [
        "div", "li", "tr", "section", "article", "header", "footer", "main", "nav", "address", "dt", "dd",
        "figcaption", "caption", "center", "form", "fieldset",
    ]
    private static let empty: Set<String> = [
        "br", "img", "hr", "meta", "link", "input", "wbr", "area", "base", "col", "source", "track", "param",
    ]
    /// What the app cannot show. The words inside are only for browsers that cannot either.
    private static let unknownObjects: Set<String> = [
        "iframe", "video", "audio", "object", "embed", "svg", "canvas", "math",
    ]
    private static let invisible: Set<String> = ["script", "style", "title", "template"]

    private static func heading(_ name: String) -> Int? {
        guard name.count == 2, name.first == "h", let level = name.last?.wholeNumberValue, (1...6).contains(level)
        else { return nil }
        return level
    }

    private mutating func open(_ tag: HTMLTokenizer.Tag, in tokenizer: inout HTMLTokenizer) {
        let name = tag.name
        if Self.invisible.contains(name) {
            tokenizer.skipContents(of: name, orToTheEnd: true)
            return
        }
        if Self.unknownObjects.contains(name) {
            hasUnknownObjects = true
            if name != "embed", !tag.isSelfClosing { tokenizer.skipContents(of: name, orToTheEnd: false) }
            return
        }

        switch name {
        case "br":
            // Two of them in a row leave an empty line.
            breaks += 1
            pendingSpace = nil
            return
        case "hr":
            breakLine(isParagraph: true)
            return
        case "img":
            addPicture(tag)
            return
        case _ where Self.empty.contains(name):
            return
        default:
            break
        }

        closeImpliedElements(before: name)
        breakLine(around: name)
        elements.append(OpenElement(name: name, outer: style, counter: name == "ol" ? 0 : nil))
        apply(tag)
        if name == "li" { addListMarker() }
        if ["td", "th"].contains(name), !isAtLineStart, breaks == 0 {
            append("\t")
            pendingSpace = nil
        }
    }

    private mutating func apply(_ tag: HTMLTokenizer.Tag) {
        switch tag.name {
        case "b", "strong", "th": style.intent.insert(.stronglyEmphasized)
        case "i", "em", "cite": style.intent.insert(.emphasized)
        case "s", "strike", "del": style.intent.insert(.strikethrough)
        case "code", "kbd", "samp", "tt": style.intent.insert(.code)
        case "u", "ins": style.underlined = true
        case "a": style.link = MessageBody.linkURL(tag.attributes["href"])
        case "ul", "ol", "blockquote": style.indent += 1
        case "pre": style.keepsSpaces = true
        case let name: if let level = Self.heading(name) { style.heading = level }
        }
        guard let css = tag.attributes["style"]?.lowercased().filter({ !$0.isWhitespace }) else { return }
        if css.contains(/font-weight:(?:bold|[6-9]00)/) { style.intent.insert(.stronglyEmphasized) }
        if css.contains("font-style:italic") { style.intent.insert(.emphasized) }
        if css.contains(/text-decoration[a-z-]*:[^;]*underline/) { style.underlined = true }
        if css.contains(/text-decoration[a-z-]*:[^;]*line-through/) { style.intent.insert(.strikethrough) }
    }

    /// The end tags of these elements are often left out.
    private mutating func closeImpliedElements(before name: String) {
        let (closed, limits): (Set<String>, Set<String>) =
            switch name {
            case "li": (["li"], ["ul", "ol"])
            case "td", "th": (["td", "th"], ["tr", "table"])
            case "tr": (["tr"], ["table"])
            case "p": (["p"], ["td", "th", "li", "blockquote", "div"])
            default: ([], [])
            }
        for element in elements.reversed() {
            if limits.contains(element.name) { return }
            if closed.contains(element.name) {
                close(element.name)
                return
            }
        }
    }

    private mutating func close(_ name: String) {
        if name == "br" || name == "p", !elements.contains(where: { $0.name == name }) {
            // Browsers read a lone </br> or </p> as a break.
            breakLine(isParagraph: name == "p")
            return
        }
        guard let index = elements.lastIndex(where: { $0.name == name }) else { return }
        style = elements[index].outer
        elements.removeSubrange(index...)
        breakLine(around: name)
    }

    /// Ends the line before and after an element that has lines of its own.
    private mutating func breakLine(around name: String) {
        if Self.paragraphs.contains(name) || Self.heading(name) != nil {
            breakLine(isParagraph: true)
        } else if Self.lines.contains(name) {
            breakLine()
        }
    }

    private mutating func addListMarker() {
        var marker = "•\t"
        if let index = elements.lastIndex(where: { ["ul", "ol"].contains($0.name) }),
            let counter = elements[index].counter
        {
            elements[index].counter = counter + 1
            marker = "\(counter + 1).\t"
        }
        startLine()
        // The marker is not part of a link or of bold text.
        let current = style
        style = Style(indent: current.indent)
        append(marker)
        style = current
    }

    private mutating func addPicture(_ tag: HTMLTokenizer.Tag) {
        guard let url = MessageBody.pictureURL(tag.attributes["src"]) else {
            hasUnknownObjects = true
            return
        }
        finishText()
        let description = tag.attributes["alt"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        parts.append(
            .picture(
                BodyPicture(url: url, link: style.link, description: description?.isEmpty == false ? description : nil)))
    }
}
