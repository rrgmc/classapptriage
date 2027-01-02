import SwiftUI

/// Says above the tab bar that the messages are invented, and ends the demo.
struct DemoBar: View {
    let exit: () -> Void

    var body: some View {
        FloatingBar {
            Text(.Demo.note)
        } buttons: {
            Button(.Demo.exit, action: exit).fontWeight(.semibold)
        }
    }
}
