import Foundation
import Testing
import TriageKit

@testable import ClassAppTriageiOS

/// Every text of every string catalog exists in both languages, and speaks of an iPhone.
struct TextTests {
    private struct Missing: Error {}

    private func bundle(_ language: String) throws -> Bundle {
        guard let url = Bundle.main.url(forResource: language, withExtension: "lproj"), let bundle = Bundle(url: url)
        else { throw Missing() }
        return bundle
    }

    /// The keys of every table, from the files that the string catalogs become.
    private func keys(_ language: String) throws -> [String: Set<String>] {
        var keys: [String: Set<String>] = [:]
        for file in try FileManager.default.contentsOfDirectory(at: bundle(language).bundleURL, includingPropertiesForKeys: nil) {
            guard let content = NSDictionary(contentsOf: file) as? [String: Any] else { continue }
            keys[file.deletingPathExtension().lastPathComponent, default: []].formUnion(content.keys)
        }
        return keys
    }

    @Test func bothLanguagesHaveTheSameTexts() throws {
        let english = try keys("en")
        #expect(english.count >= 8)
        #expect(try keys("pt-BR") == english)
    }

    @Test(arguments: ["en", "pt-BR"])
    func noTextIsEmptyOrSpeaksOfAMac(_ language: String) throws {
        let bundle = try bundle(language)
        for (table, keys) in try keys(language) {
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: nil, table: table)
                #expect(!text.isEmpty && text != key, "\(table).\(key)")
                #expect(!text.contains(/\bMac\b/), "\(table).\(key)")
            }
        }
    }

    @Test(arguments: [("en", "Triage", "Triage for ClassApp"), ("pt-BR", "Triagem", "Triagem para ClassApp")])
    func theNameIsShortUnderTheIcon(language: String, short: String, full: String) throws {
        let bundle = try bundle(language)
        #expect(bundle.localizedString(forKey: "CFBundleDisplayName", value: nil, table: "InfoPlist").hasPrefix(short + " "))
        #expect(bundle.localizedString(forKey: "CFBundleName", value: nil, table: "InfoPlist").hasPrefix(full))
        #expect(String(localized: .App.appName).contains("ClassApp"))
    }
}
