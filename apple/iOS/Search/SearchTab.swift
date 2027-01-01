import SwiftUI

/// The search in the stored messages of an inbox.
struct SearchTab: View {
    let screen: MainScreenModel

    var body: some View {
        TabFrame(screen: screen) { Placeholder(systemImage: "magnifyingglass") }
    }
}
