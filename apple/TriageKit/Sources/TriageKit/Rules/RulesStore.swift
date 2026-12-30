import ClassAppTriage
import Foundation
import Observation

/// The rules that split the messages into Important and Routine, in a file with the portable format of
/// `classapp-lib`. Without a file, or with one that cannot be read, they are the default rules.
@MainActor @Observable
public final class RulesStore {
    public private(set) var config: TriageConfig
    private let file: URL

    /// Keeps the rules in `folder`, which a logout leaves alone.
    public init(folder: URL) {
        file = folder.appending(path: "rules.json")
        config = (try? Data(contentsOf: file)).flatMap { try? TriageConfig(json: $0) } ?? .default
    }

    public func save(_ config: TriageConfig) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try config.jsonData().write(to: file, options: .atomic)
        self.config = config
    }

    public func resetToDefaults() throws { try save(.default) }
}
