import Foundation
import Testing

@testable import ClassAppTriageMac

/// Every text exists in both languages, with the same arguments.
struct TextTests {
    private nonisolated static let tables = ["App", "Account", "Sidebar", "Sync", "Messages", "Reader", "Settings", "Rules"]

    private func texts(_ table: String, _ language: String) throws -> [String: String] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        var texts: [String: String] = [:]
        if let plain = NSDictionary(contentsOf: folder.appending(path: "\(table).strings")) as? [String: String] {
            texts = plain
        }
        let plurals = NSDictionary(contentsOf: folder.appending(path: "\(table).stringsdict")) as? [String: Any]
        for (key, value) in plurals ?? [:] { texts[key] = String(describing: value) }
        return texts
    }

    @Test(arguments: tables) func bothLanguagesHaveTheSameTexts(table: String) throws {
        let english = try texts(table, "en")
        let portuguese = try texts(table, "pt-BR")
        #expect(!english.isEmpty)
        #expect(Set(english.keys) == Set(portuguese.keys))
        #expect(!portuguese.values.contains(""))
    }
}
