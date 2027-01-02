#if DEBUG
    import UIKit

    /// Taps what has a given label, for the pictures: `--tap-on=Settings/Log Out…` taps one after the other.
    ///
    /// It uses what VoiceOver uses, so a label that it does not find is also missing for VoiceOver. SwiftUI only
    /// offers that in a simulator whose accessibility is switched on: see `apple/README.md`.
    enum InventedTaps {
        static func run() async {
            guard let labels = InventedMode.value(of: "--tap-on") else { return }
            for label in labels.split(separator: "/") {
                // A sheet or a menu may still be opening.
                try? await Task.sleep(for: .seconds(1))
                let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                let didTap = windows.reversed().contains { tap(String(label), in: $0, control: nil) }
                if !didTap { print("--tap-on: nothing took a tap on \"\(label)\"") }
            }
        }

        /// Whether something in `parent` took the tap. A control of UIKit, such as a button in a toolbar, takes
        /// it for the texts inside it.
        private static func tap(_ label: String, in parent: NSObject, control: UIControl?) -> Bool {
            let control = parent as? UIControl ?? control
            if parent.isAccessibilityElement, parent.accessibilityLabel == label {
                if let control {
                    control.performPrimaryAction()
                    return true
                }
                if parent.accessibilityActivate() { return true }
            }
            var children = (parent.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if let view = parent as? UIView {
                if view.isHidden { return false }
                // The one in front comes first.
                children += view.subviews.reversed() as [NSObject]
            }
            return children.contains { tap(label, in: $0, control: control) }
        }
    }
#endif
