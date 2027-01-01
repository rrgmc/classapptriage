import Foundation

/// The pictures, documents, sound and video of the invented messages.
enum InventedFiles {
    /// The folder that the Android app uses too.
    static let folder = Bundle.module.resourceURL!.appending(path: "demo")

    static func data(for name: String) -> Data? {
        // A name never leaves the folder.
        guard !name.contains("/"), !name.hasPrefix(".") else { return nil }
        return try? Data(contentsOf: folder.appending(path: name))
    }
}
