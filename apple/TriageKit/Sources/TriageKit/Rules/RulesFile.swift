import ClassAppTriage
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Why a text or a file does not contain rules.
public enum RulesFileProblem: Error, Hashable, Sendable {
    /// There is nothing in it.
    case empty
    case unreadable
    case notJSON
    /// The format has no such key. `place` is where it stands, such as "routine[1].sender".
    case unknownKey(place: String)
    /// `place` is empty when it is unknown.
    case wrongValue(place: String)
}

/// The rules as a JSON file that every app with `classapp-lib` reads.
public struct RulesFile: Hashable, Sendable {
    public static let name = "classapp-rules.json"
    public var config: TriageConfig

    public init(_ config: TriageConfig) { self.config = config }

    public init(data: Data) throws(RulesFileProblem) {
        if String(data: data, encoding: .utf8)?.allSatisfy(\.isWhitespace) == true { throw .empty }
        do {
            config = try TriageConfig(json: data)
        } catch {
            let problem = RulesFileProblem(error)
            // Foundation does not always say where a wrong number stands.
            let isJSON = (try? JSONSerialization.jsonObject(with: data)) != nil
            throw problem == .notJSON && isJSON ? .wrongValue(place: "") : problem
        }
    }

    public init(text: String) throws(RulesFileProblem) { try self.init(data: Data(text.utf8)) }

    /// Reads a file that the person chose.
    public init(contentsOf url: URL) throws(RulesFileProblem) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw .unreadable }
        try self.init(data: data)
    }

    public func data() throws -> Data { try config.jsonData() }
    public func text() throws -> String { String(decoding: try data(), as: UTF8.self) }
}

extension RulesFile: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try $0.data() }
            .suggestedFileName(name)
    }
}

extension RulesFileProblem {
    private static let keys: Set<String> = [
        "important", "routine", "name", "labels", "labelIds", "senders", "senderIds", "summaryPrefixes",
        "summaryContains",
    ]

    fileprivate init(_ error: any Error) {
        let path: [any CodingKey]
        switch error {
        case DecodingError.dataCorrupted(let context): path = context.codingPath
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context),
            DecodingError.keyNotFound(_, let context):
            path = context.codingPath
            // The file is JSON, but not an object.
            if path.isEmpty {
                self = .wrongValue(place: "")
                return
            }
        default: path = []
        }
        guard let last = path.last else {
            self = .notJSON
            return
        }
        let place = path.reduce("") { place, key in
            if let index = key.intValue { return "\(place)[\(index + 1)]" }
            return place.isEmpty ? key.stringValue : "\(place).\(key.stringValue)"
        }
        let isUnknown = last.intValue == nil && !Self.keys.contains(last.stringValue)
        // A key can also be known, but only in another place.
        let isMisplaced = last.intValue == nil && (path.count == 1) != ["important", "routine"].contains(last.stringValue)
        self = isUnknown || isMisplaced ? .unknownKey(place: place) : .wrongValue(place: place)
    }
}
