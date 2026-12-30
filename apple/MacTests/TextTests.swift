import Foundation
import Testing

@testable import ClassAppTriageMac

/// Every text of every string catalog exists in both languages.
struct TextTests {
    private struct Missing: Error {}

    private func texts(_ language: String) throws -> [String: [String: String]] {
        guard let folder = Bundle.main.url(forResource: language, withExtension: "lproj") else { throw Missing() }
        var texts: [String: [String: String]] = [:]
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            guard let content = NSDictionary(contentsOf: file) as? [String: Any] else { continue }
            for (key, value) in content {
                texts[file.deletingPathExtension().lastPathComponent, default: [:]][key] = String(describing: value)
            }
        }
        return texts
    }

    @Test func bothLanguagesHaveTheSameTexts() throws {
        let english = try texts("en")
        let portuguese = try texts("pt-BR")
        #expect(english.count >= 8)
        #expect(Set(english.keys) == Set(portuguese.keys))
        for (table, texts) in english {
            #expect(Set(texts.keys) == Set((portuguese[table] ?? [:]).keys), "\(table)")
            #expect(!(portuguese[table] ?? [:]).values.contains(""), "\(table)")
        }
    }
}
