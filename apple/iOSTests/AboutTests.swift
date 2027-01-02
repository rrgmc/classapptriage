import Foundation
import Testing
import UIKit

@testable import ClassAppTriageiOS

/// What the app says about itself, and what the system reads about it.
struct AboutTests {
    private struct Packages: Decodable {
        struct Pin: Decodable { var identity: String }
        var pins: [Pin]
    }

    /// The simulator reads the file of the project where it is.
    @Test func everyPackageHasItsLicense() throws {
        let apple = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: apple.appending(path: "TriageKit/Package.resolved"))
        let packages = try JSONDecoder().decode(Packages.self, from: data).pins.map(\.identity)
        #expect(Set(LibraryLicense.all.map(\.name)) == Set(packages))
        for library in LibraryLicense.all {
            #expect(library.text.contains("Copyright"), "\(library.name)")
            #expect(library.flowingText.split(separator: "\n").count < library.text.split(separator: "\n").count)
            #expect(library.flowingText.filter { !$0.isWhitespace } == library.text.filter { !$0.isWhitespace })
        }
    }

    @Test func theLinksArePagesOfTheProject() {
        #expect(PrivacyPolicy.url.absoluteString.hasPrefix("https://rrgmc.github.io/classapptriage/privacy"))
        #expect(ProjectPage.url.absoluteString.hasPrefix("https://github.com/rrgmc/classapptriage"))
    }

    @Test func aboutFindsTheIcon() {
        #expect(UIImage(named: AppIcon.file) != nil)
    }

    /// The App Store refuses an app whose use of `UserDefaults` has no reason in this file.
    @Test func thePrivacyManifestIsInTheApp() throws {
        let file = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let content = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        let manifest = try #require(content as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let reasons = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(reasons.map { $0["NSPrivacyAccessedAPIType"] as? String } == ["NSPrivacyAccessedAPICategoryUserDefaults"])
        #expect(reasons.first?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }
}
