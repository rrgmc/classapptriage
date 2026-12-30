import ClassApp
import Foundation

/// A text without the differences that a search ignores: case, accents and the width of letters.
func foldedText(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
        .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
}

/// The words that a search looks for.
public struct SearchWords: Hashable, Sendable {
    let words: Set<String>

    public init(_ query: String) { words = Set(foldedText(query).split(whereSeparator: \.isWhitespace).map(String.init)) }

    public var isEmpty: Bool { words.isEmpty }

    func match(_ texts: [String]) -> Bool { words.allSatisfy { word in texts.contains { $0.contains(word) } } }
}

/// Searches the messages on this device: the sender, the summary, the label, and the full text of those
/// whose contents are stored. It needs no connection.
public actor MessageSearch {
    private struct Contents {
        var source: Data
        var text: String
    }

    private let store: MailStore
    /// The texts of the last search, because reading them from the messages takes a while.
    private var contents: [MessageKey: Contents] = [:]

    public init(store: MailStore) { self.store = store }

    /// The messages that contain every word, wherever it stands in the message.
    public func matches(for words: SearchWords, in messages: [ListedMessage]) async throws -> Set<MessageKey> {
        if words.isEmpty { return [] }
        for inboxID in Set(messages.map(\.key.inboxID)) { try await readContents(inboxID: inboxID) }
        var result: Set<MessageKey> = []
        for message in messages {
            var texts = [message.otherParty, message.message.entity?.fullname, message.message.summary,
                message.message.label?.title,
            ].compactMap(\.self).map(foldedText)
            if let contents = contents[message.key] { texts.append(contents.text) }
            if words.match(texts) { result.insert(message.key) }
        }
        return result
    }

    /// Forgets the texts of the messages.
    public func clear() { contents = [:] }

    private func readContents(inboxID: Int) async throws {
        let stored = try await store.detailData(inboxID: inboxID)
        contents = contents.filter { $0.key.inboxID != inboxID || stored[$0.key] != nil }
        for (key, source) in stored where contents[key]?.source != source {
            try Task.checkCancellation()
            let text = MailStore.decode(MessageDetail.self, source).map(Self.text) ?? ""
            contents[key] = Contents(source: source, text: text)
        }
    }

    private static func text(of message: MessageDetail) -> String {
        var texts = [message.subject ?? ""]
        for part in MessageBody(parsing: message.body).parts {
            switch part {
            case .text(let text): texts.append(String(text.characters))
            case .picture(let picture): texts.append(picture.description ?? "")
            }
        }
        for report in message.reports {
            texts.append(report.name)
            for row in report.results { texts += [row.name, row.displayValue] }
        }
        texts += message.medias.compactMap(\.filename)
        return foldedText(texts.joined(separator: "\n"))
    }
}

extension MailStore {
    /// The stored full messages of an inbox, not decoded yet.
    func detailData(inboxID: Int) throws -> [MessageKey: Data] {
        let rows = try database().query("SELECT id, json FROM message_detail WHERE inbox_id = ?", [.integer(inboxID)]) {
            (MessageKey(inboxID: inboxID, messageID: $0.int(0)), $0.data(1))
        }
        return Dictionary(uniqueKeysWithValues: rows)
    }
}
