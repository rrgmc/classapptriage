import SwiftUI

/// A library in the app, and the text of its license.
struct LibraryLicense: Identifiable {
    var name: String
    var address: URL
    /// The name of a text file in this folder.
    var file: String

    var id: String { name }
    var text: String {
        let url = Bundle.main.url(forResource: file, withExtension: "txt")
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.trimmingCharacters(in: .newlines) ?? ""
    }

    /// Every package in `Package.resolved`. A new one needs a line here.
    static let all = [
        LibraryLicense(
            name: "classapp-lib", address: URL(string: "https://github.com/rrgmc/classapp-lib")!,
            file: "mit-license-rangel-reale"),
        LibraryLicense(
            name: "personal-ai-shared", address: URL(string: "https://github.com/RangelReale/personal-ai-shared")!,
            file: "mit-license-rangel-reale"),
    ]
}

struct LicensesWindow: View {
    static let id = "licenses"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(.About.licensesExplanation)
                ForEach(LibraryLicense.all) { library in
                    VStack(alignment: .leading, spacing: 8) {
                        Link(library.name, destination: library.address).font(.headline)
                        Text(library.text).font(.callout).textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .frame(minWidth: 420, idealWidth: 560, minHeight: 300, idealHeight: 480)
    }
}
