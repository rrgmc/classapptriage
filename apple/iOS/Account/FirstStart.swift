import Foundation
import TriageKit

/// iOS deletes the files of an app together with it, but not its entries in the Keychain. A person who installs
/// the app again would be signed in without a question.
enum FirstStart {
    /// Deletes the session of an earlier copy. `folder` holds the data of the app, and every start makes it.
    static func forgetOldSession(in tokenStore: any TokenStore, folder: URL) {
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { return }
        try? tokenStore.clear()
    }
}
