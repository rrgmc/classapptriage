import SwiftUI

/// The way into the demo, on the sign-in screen. It stays in the background: most people have an account.
struct DemoLink: View {
    let start: () -> Void

    var body: some View {
        Button(action: start) { Text(.Demo.start).underline() }
            .buttonStyle(.plain)
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
