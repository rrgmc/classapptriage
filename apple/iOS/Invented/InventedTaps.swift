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
                var didTap = false
                repeat {
                    didTap = windows.reversed().contains { tap(String(label), in: $0, control: nil) }
                    if didTap { break }
                    // A list only has the rows on the screen.
                } while await scrollDown(windows)
                if !didTap { print("--tap-on: nothing took a tap on \"\(label)\"") }
            }
        }

        /// Scrolls the list in front by less than a screen. False at its end.
        private static func scrollDown(_ windows: [UIWindow]) async -> Bool {
            func lists(in view: UIView) -> [UICollectionView] {
                if view.isHidden { return [] }
                return ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(lists)
            }
            guard let list = windows.flatMap(lists).last else { return false }
            let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
            guard list.contentOffset.y < end - 1 else { return false }
            list.contentOffset.y = min(end, list.contentOffset.y + list.bounds.height * 0.6)
            try? await Task.sleep(for: .milliseconds(300))
            return true
        }

        /// Scrolls the longest view that is no list, such as a message, or the list of an open sheet, such as the settings: 0
        /// is its top, and 1 its end.
        static func scroll(to part: Double, inSheet: Bool) async {
            // The pictures of a message may still be loading.
            try? await Task.sleep(for: .seconds(1.5))
            func scrollViews(in view: UIView) -> [UIScrollView] {
                ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
            }
            func length(_ view: UIScrollView) -> CGFloat {
                let insets = view.adjustedContentInset
                return view.contentSize.height + insets.top + insets.bottom - view.bounds.height
            }
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            let sheets = windows.compactMap { $0.rootViewController?.presentedViewController?.view }
            let roots: [UIView] = inSheet ? sheets : windows
            let found = roots.flatMap(scrollViews).filter { $0.window != nil && $0 is UICollectionView == inSheet }
            guard let view = found.max(by: { length($0) < length($1) }) else { return }
            view.contentOffset.y = max(0, length(view)) * part - view.adjustedContentInset.top
        }

        /// Whether something in `parent` took the tap. A control of UIKit, such as a button in a toolbar, takes
        /// it for the texts inside it.
        private static func tap(_ label: String, in parent: NSObject, control: UIControl?) -> Bool {
            let control = parent as? UIControl ?? control
            if parent.isAccessibilityElement, parent.accessibilityLabel == label {
                if let control {
                    control.sendActions(for: .primaryActionTriggered)
                    control.sendActions(for: .touchUpInside)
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
