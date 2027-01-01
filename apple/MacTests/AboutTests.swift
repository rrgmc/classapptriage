import Foundation
import Testing

@testable import ClassAppTriageMac

struct AboutTests {
    @Test func everyLibraryHasItsLicense() {
        #expect(!LibraryLicense.all.isEmpty)
        for library in LibraryLicense.all { #expect(library.text.contains("Copyright"), "\(library.name)") }
    }

    @Test func thePolicyIsAPageOfTheProject() {
        #expect(PrivacyPolicy.url.absoluteString.hasPrefix("https://rrgmc.github.io/classapptriage/privacy"))
    }
}
