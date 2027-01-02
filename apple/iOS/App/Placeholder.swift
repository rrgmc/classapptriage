import SwiftUI

/// Stands in for a tab that a later milestone builds. The last one deletes this file and its texts.
struct Placeholder: View {
    let systemImage: String

    var body: some View {
        ContentUnavailableView {
            Label(.Placeholder.title, systemImage: systemImage)
        } description: {
            Text(.Placeholder.explanation)
        }
    }
}
