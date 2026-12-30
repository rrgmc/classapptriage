import ClassApp
import Foundation

/// The parts of a message that are shared, exported and printed.
///
/// The recipients and the label are left out on purpose: they can name a child or a class.
public struct SharedMessage: Hashable, Sendable {
    public var title: String
    public var sender: String
    public var date: Date?
    /// The addresses of the links are written out, because nobody can click them on paper.
    public var body: MessageBody
    public var reports: [Report]
    /// The attached images, which the picture and the pages show.
    public var images: [Media]
    /// The other attachments. Only their names are listed.
    public var otherFiles: [Media]
    public var unsupported: [UnsupportedContent]

    public init(_ detail: MessageDetail, body: MessageBody, unsupported: [UnsupportedContent]) {
        let subject = detail.subject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        title = subject.isEmpty ? detail.summary : subject
        sender = detail.entity?.fullname ?? ""
        date = detail.sentAt ?? detail.created
        self.body = body
        self.body.parts = body.parts.map { part in
            if case .text(let text) = part { .text(text.withLinkAddresses()) } else { part }
        }
        reports = detail.reports.filter { !$0.results.isEmpty }
        func isImage(_ media: Media) -> Bool { media.type == "IMAGE" && media.displayURI?.isEmpty == false }
        images = detail.medias.filter(isImage)
        otherFiles = detail.medias.filter { !isImage($0) }
        self.unsupported = unsupported
    }

    /// The words around a shared message, in the language of the app.
    public struct Words: Sendable {
        public var date: @Sendable (Date) -> String
        /// Gets the names of the attachments.
        public var attachments: @Sendable (String) -> String
        /// Gets the names of the parts that are missing.
        public var notIncluded: @Sendable (String) -> String
        public var part: @Sendable (UnsupportedContent) -> String
        public var images: String
        public var unknownPart: String

        public init(
            date: @escaping @Sendable (Date) -> String, attachments: @escaping @Sendable (String) -> String,
            notIncluded: @escaping @Sendable (String) -> String,
            part: @escaping @Sendable (UnsupportedContent) -> String, images: String, unknownPart: String
        ) {
            self.date = date
            self.attachments = attachments
            self.notIncluded = notIncluded
            self.part = part
            self.images = images
            self.unknownPart = unknownPart
        }
    }

    /// The closing lines: the names of the attachments, and what is missing.
    public func footer(_ words: Words, showsImages: Bool, lacksImages: Bool = false) -> [String] {
        let listed = showsImages ? otherFiles : images + otherFiles
        let names = listed.compactMap(\.filename).filter { !$0.isEmpty }
        let hasPictures = body.parts.contains { if case .picture = $0 { true } else { false } }
        var missing: [String] = []
        if lacksImages || (hasPictures && !showsImages) { missing.append(words.images) }
        if unsupported.isEmpty, body.hasUnknownObjects { missing.append(words.unknownPart) }
        missing += unsupported.map(words.part)

        var lines: [String] = []
        if !names.isEmpty { lines.append(words.attachments(names.joined(separator: ", "))) }
        if !missing.isEmpty { lines.append(words.notIncluded(missing.joined(separator: ", "))) }
        return lines
    }

    public func plainText(_ words: Words) -> String {
        let byline = [sender, date.map(words.date) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        var parts = [[title, byline].filter { !$0.isEmpty }.joined(separator: "\n")]
        for case .text(let text) in body.parts { parts.append(text.plainLines()) }
        for report in reports {
            let rows = report.results.map { "\($0.name): \($0.displayValue)" }
            parts.append(([report.name] + rows).joined(separator: "\n"))
        }
        parts.append(footer(words, showsImages: false).joined(separator: "\n"))
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

extension AttributedString {
    /// Writes the address of each link after it, unless the text of the link already shows it.
    func withLinkAddresses() -> AttributedString {
        var result = AttributedString()
        for (link, range) in runs[\.link] {
            result += self[range]
            guard let link, let address = Self.address(of: link, notIn: String(self[range].characters)) else { continue }
            var addition = AttributedString(" (\(address))")
            if let last = self[range].runs.last { addition[BodyAttributes.Indent.self] = last[BodyAttributes.Indent.self] }
            result += addition
        }
        return result
    }

    static func address(of link: URL, notIn text: String) -> String? {
        func bare(_ text: String) -> String {
            var text = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            for start in ["mailto:", "tel:", "https://", "http://", "www."] where text.hasPrefix(start) {
                text.removeFirst(start.count)
            }
            while text.hasSuffix("/") { text.removeLast() }
            return text
        }
        var address = link.absoluteString
        for start in ["mailto:", "tel:"] where address.lowercased().hasPrefix(start) {
            address.removeFirst(start.count)
        }
        address = address.removingPercentEncoding ?? address
        return address.isEmpty || bare(text).contains(bare(address)) ? nil : address
    }

    /// The text with the markers and the indents of its lists as plain characters.
    func plainLines() -> String {
        var lines: [String] = []
        for line in characters.split(separator: "\n", omittingEmptySubsequences: false) {
            let plain = String(line)
            let depth = line.isEmpty ? 0 : self[line.startIndex..<line.endIndex].runs.first?[BodyAttributes.Indent.self] ?? 0
            let marked = plain.replacing(/^(•|\d+\.)\t/) { "\($0.1) " }
            lines.append(String(repeating: "    ", count: Swift.max(depth - 1, 0)) + marked)
        }
        return lines.joined(separator: "\n")
    }
}
