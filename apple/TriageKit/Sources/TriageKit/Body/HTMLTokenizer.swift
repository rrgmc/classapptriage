import Foundation

/// Splits HTML into tags and text.
struct HTMLTokenizer {
    struct Tag: Equatable {
        /// In lowercase.
        var name: String
        /// The names are in lowercase. The first of two equal ones counts.
        var attributes: [String: String] = [:]
        var isSelfClosing = false
    }

    enum Token: Equatable {
        case text(String)
        case start(Tag)
        case end(String)
    }

    private let source: [UInt8]
    private var position = 0

    init(_ html: String) { source = Array(html.utf8) }

    mutating func next() -> Token? {
        while position < source.count {
            if source[position] != UInt8(ascii: "<") { return readText() }
            switch readMarkup() {
            case .token(let token): return token
            case .nothing: continue
            case .text: return readText()
            }
        }
        return nil
    }

    /// Moves behind the end tag of an element. Without an end tag, it moves to the end when
    /// `orToTheEnd` is true, and else nowhere.
    mutating func skipContents(of name: String, orToTheEnd: Bool) {
        let start = position
        while let open = index(of: "<", from: position) {
            position = open + 1
            guard byte(at: position) == UInt8(ascii: "/") else { continue }
            position += 1
            if readName() == name {
                position = index(of: ">", from: position).map { $0 + 1 } ?? source.count
                return
            }
        }
        position = orToTheEnd ? source.count : start
    }

    // MARK: - Reading

    private func byte(at index: Int) -> UInt8? { index < source.count ? source[index] : nil }

    private func index(of character: Unicode.Scalar, from start: Int) -> Int? {
        start < source.count ? source[start...].firstIndex(of: UInt8(ascii: character)) : nil
    }

    private func string(_ range: Range<Int>) -> String { String(decoding: source[range], as: UTF8.self) }

    private static func isLetter(_ byte: UInt8?) -> Bool {
        guard let byte else { return false }
        return (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
    }

    private static func isSpace(_ byte: UInt8) -> Bool { [0x20, 0x09, 0x0A, 0x0C, 0x0D].contains(byte) }

    private mutating func readText() -> Token {
        let start = position
        // The first character is text, even when it is a "<" that starts nothing.
        position = index(of: "<", from: position + 1) ?? source.count
        return .text(HTMLEntities.decode(string(start..<position)))
    }

    private enum Markup {
        case token(Token)
        /// A comment or a declaration.
        case nothing
        /// The "<" starts no markup.
        case text
    }

    /// Reads what starts with "<".
    private mutating func readMarkup() -> Markup {
        switch byte(at: position + 1) {
        case UInt8(ascii: "!"), UInt8(ascii: "?"):
            if string(position..<min(position + 4, source.count)) == "<!--" {
                position = endOfComment(from: position + 4)
            } else {
                position = index(of: ">", from: position).map { $0 + 1 } ?? source.count
            }
            return .nothing
        case UInt8(ascii: "/") where Self.isLetter(byte(at: position + 2)):
            position += 2
            let name = readName()
            position = index(of: ">", from: position).map { $0 + 1 } ?? source.count
            return .token(.end(name))
        case let byte where Self.isLetter(byte):
            position += 1
            return .token(.start(readStartTag()))
        default:
            return .text
        }
    }

    private func endOfComment(from start: Int) -> Int {
        var search = start
        while let dash = index(of: "-", from: search) {
            if string(dash..<min(dash + 3, source.count)) == "-->" { return dash + 3 }
            search = dash + 1
        }
        return source.count
    }

    private mutating func readName() -> String {
        let start = position
        while let byte = byte(at: position), !Self.isSpace(byte), byte != UInt8(ascii: ">"), byte != UInt8(ascii: "/") {
            position += 1
        }
        return string(start..<position).lowercased()
    }

    private mutating func skipSpaces() {
        while let byte = byte(at: position), Self.isSpace(byte) { position += 1 }
    }

    private mutating func readStartTag() -> Tag {
        var tag = Tag(name: readName())
        while true {
            skipSpaces()
            switch byte(at: position) {
            case nil:
                return tag
            case UInt8(ascii: ">"):
                position += 1
                return tag
            case UInt8(ascii: "/"):
                position += 1
                tag.isSelfClosing = byte(at: position) == UInt8(ascii: ">")
            default:
                let (name, value) = readAttribute()
                if tag.attributes[name] == nil { tag.attributes[name] = value }
            }
        }
    }

    private mutating func readAttribute() -> (name: String, value: String) {
        let start = position
        position += 1  // a name can start with "="
        while let byte = byte(at: position), !Self.isSpace(byte),
            ![UInt8(ascii: "="), UInt8(ascii: ">"), UInt8(ascii: "/")].contains(byte)
        {
            position += 1
        }
        let name = string(start..<position).lowercased()
        skipSpaces()
        guard byte(at: position) == UInt8(ascii: "=") else { return (name, "") }
        position += 1
        skipSpaces()
        let valueStart: Int
        let valueEnd: Int
        if let quote = byte(at: position), [UInt8(ascii: "\""), UInt8(ascii: "'")].contains(quote) {
            valueStart = position + 1
            valueEnd = valueStart < source.count ? source[valueStart...].firstIndex(of: quote) ?? source.count : source.count
            position = min(valueEnd + 1, source.count)
        } else {
            valueStart = position
            while let byte = byte(at: position), !Self.isSpace(byte), byte != UInt8(ascii: ">") { position += 1 }
            valueEnd = position
        }
        return (name, valueStart < valueEnd ? HTMLEntities.decode(string(valueStart..<valueEnd)) : "")
    }
}

/// Reads the character references of HTML, such as `&amp;`, `&ccedil;` and `&#8211;`.
enum HTMLEntities {
    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(?:#[xX]([0-9a-fA-F]{1,6});?|#([0-9]{1,7});?|([a-zA-Z][a-zA-Z0-9]{1,31});)/) { match in
            let (whole, hexadecimal, decimal, name) = match.output
            if let name { return named[String(name)].map(String.init) ?? String(whole) }
            let number = hexadecimal.flatMap { UInt32($0, radix: 16) } ?? decimal.flatMap { UInt32($0) }
            guard let number, number != 0, let scalar = Unicode.Scalar(number) else { return "\u{FFFD}" }
            return String(Character(scalar))
        }
    }

    /// The names of the Latin letters, and the signs that text editors write.
    private static let named: [String: Character] = {
        var table: [String: Character] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
            "ndash": "–", "mdash": "—", "lsquo": "‘", "rsquo": "’", "sbquo": "‚", "ldquo": "“", "rdquo": "”",
            "bdquo": "„", "bull": "•", "hellip": "…", "euro": "€", "trade": "™", "larr": "←", "uarr": "↑",
            "rarr": "→", "darr": "↓", "harr": "↔", "minus": "−", "ne": "≠", "le": "≤", "ge": "≥", "infin": "∞",
            "ensp": "\u{2002}", "emsp": "\u{2003}", "thinsp": "\u{2009}", "zwnj": "\u{200C}", "zwj": "\u{200D}",
            "lsaquo": "‹", "rsaquo": "›", "OElig": "Œ", "oelig": "œ", "Scaron": "Š", "scaron": "š", "Yuml": "Ÿ",
            "circ": "ˆ", "tilde": "˜", "dagger": "†", "permil": "‰", "hearts": "♥", "check": "✓",
        ]
        // The code points from U+00A0 to U+00FF, in their order.
        let latin = """
            nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr deg plusmn sup2 sup3 \
            acute micro para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest Agrave Aacute Acirc Atilde Auml \
            Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc \
            Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml Yacute THORN szlig agrave aacute acirc atilde auml \
            aring aelig ccedil egrave eacute ecirc euml igrave iacute icirc iuml eth ntilde ograve oacute ocirc \
            otilde ouml divide oslash ugrave uacute ucirc uuml yacute thorn yuml
            """
        for (offset, name) in latin.split(separator: " ").enumerated() {
            table[String(name)] = Character(Unicode.Scalar(UInt8(0xA0 + offset)))
        }
        return table
    }()
}
