import Foundation

/// A picture inside the text of a message.
public struct BodyPicture: Hashable, Sendable {
    /// An `https:` or `data:image/` address.
    public var url: URL
    /// Set when the picture is a link.
    public var link: URL?
    /// What the picture shows, in the words of the sender.
    public var description: String?

    public init(url: URL, link: URL? = nil, description: String? = nil) {
        self.url = url
        self.link = link
        self.description = description
    }
}

/// The body of a message, HTML or plain text, as parts to show in reading order.
public struct MessageBody: Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        case text(AttributedString)
        case picture(BodyPicture)
    }

    public var parts: [Part]
    /// The body also embeds something that the app cannot show.
    public var hasUnknownObjects: Bool

    public init(parts: [Part] = [], hasUnknownObjects: Bool = false) {
        self.parts = parts
        self.hasUnknownObjects = hasUnknownObjects
    }

    public init(parsing source: String) {
        if Self.looksLikeHTML(source) {
            self = HTMLBodyParser.parse(source)
        } else {
            let text = source.replacing("\u{FFFC}", with: "").replacing("\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self.init(parts: text.isEmpty ? [] : [.text(AttributedString(text).withDetectedLinks())])
        }
    }

    public var isEmpty: Bool { parts.isEmpty }

    static func looksLikeHTML(_ text: String) -> Bool {
        text.contains(/<(?:p|br|div|span|a|b|i|strong|em|ul|ol|li|h[1-6]|img)\b/.ignoresCase())
    }

    /// The `src` of an `<img>` as an address that the app loads, or nil. Plain HTTP becomes HTTPS, as in
    /// browsers.
    static func pictureURL(_ source: String?) -> URL? {
        guard let text = source?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let start = text.prefix(11).lowercased()
        if start.hasPrefix("https://") || start == "data:image/" { return URL(string: text) }
        if start.hasPrefix("http://") { return URL(string: "https://" + text.dropFirst("http://".count)) }
        if start.hasPrefix("//") { return URL(string: "https:" + text) }
        return nil
    }

    /// The `href` of a link as an address that is safe to open, or nil.
    static func linkURL(_ target: String?) -> URL? {
        guard let text = target?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if text.hasPrefix("//") { return URL(string: "https:" + text) }
        if text.lowercased().hasPrefix("www.") { return URL(string: "https://" + text) }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
            ["https", "http", "mailto", "tel"].contains(scheme)
        else { return nil }
        return url
    }
}

// MARK: - Style

/// The styles of a message's text that Foundation has no attribute for. Bold, italic, struck-through and
/// monospaced text use `inlinePresentationIntent`, and links use `link`.
public enum BodyAttributes {
    public enum HeadingLevel: AttributedStringKey {
        public typealias Value = Int
        public static let name = "ClassAppTriage.HeadingLevel"
    }

    /// How deep a list item or a quotation is.
    public enum Indent: AttributedStringKey {
        public typealias Value = Int
        public static let name = "ClassAppTriage.Indent"
    }

    public enum Underlined: AttributedStringKey {
        public typealias Value = Bool
        public static let name = "ClassAppTriage.Underlined"
    }
}

extension AttributedString {
    /// Makes links of the web and email addresses that are plain text.
    func withDetectedLinks() -> AttributedString {
        let plain = String(characters)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return self
        }
        var result = self
        for match in detector.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            guard let url = MessageBody.linkURL(match.url?.absoluteString),
                let range = Range(match.range, in: result), result[range].runs.allSatisfy({ $0.link == nil })
            else { continue }
            result[range].link = url
        }
        return result
    }
}
