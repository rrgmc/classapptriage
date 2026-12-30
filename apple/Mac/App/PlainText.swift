import SwiftUI

extension Text {
    /// A text with words of the server or of the person in it. `Text` alone would read Markdown in them,
    /// and turn an email address into a link.
    init(plain resource: LocalizedStringResource) {
        self.init(verbatim: String(localized: resource))
    }
}
