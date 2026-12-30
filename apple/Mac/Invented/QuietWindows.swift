#if DEBUG
    import AppKit

    /// Opens every window outside the screens and behind the desktop picture, so that tests and pictures do
    /// not disturb the person who works on this Mac. It is on for tests and for `--picture`, and with
    /// `--quiet`.
    ///
    /// Both are needed: AppKit slides a window back to the screen when it opens a sheet. SwiftUI shows
    /// windows by itself, so this replaces the methods of `NSWindow` that do it, in debug builds only.
    enum QuietWindows {
        static let isOn =
            (InventedMode.isTesting || PictureMode.isOn || InventedMode.has("--quiet"))
            && !InventedMode.has("--show-windows")

        static func prepare() {
            guard isOn else { return }
            for (old, new) in [
                (#selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.quietMakeKeyAndOrderFront(_:))),
                (#selector(NSWindow.orderFront(_:)), #selector(NSWindow.quietOrderFront(_:))),
                (#selector(NSWindow.orderFrontRegardless), #selector(NSWindow.quietOrderFrontRegardless)),
                (#selector(NSWindow.orderBack(_:)), #selector(NSWindow.quietOrderBack(_:))),
                (#selector(NSWindow.order(_:relativeTo:)), #selector(NSWindow.quietOrder(_:relativeTo:))),
                (#selector(NSWindow.constrainFrameRect(_:to:)), #selector(NSWindow.quietConstrainFrameRect(_:to:))),
                (#selector(NSWindow.saveFrame(usingName:)), #selector(NSWindow.quietSaveFrame(usingName:))),
            ] {
                guard let old = class_getInstanceMethod(NSWindow.self, old),
                    let new = class_getInstanceMethod(NSWindow.self, new)
                else { continue }
                method_exchangeImplementations(old, new)
            }
        }

        static let level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)

        /// Moves a window to the screen, still behind the desktop picture. The system takes no picture of a
        /// window that is outside the screens.
        static func prepareForPicture(_ window: NSWindow) async {
            guard isOn, let screen = NSScreen.main else { return }
            for window in [window] + window.sheets { window.level = level }
            window.setFrameOrigin(screen.frame.origin)
            try? await Task.sleep(for: .milliseconds(200))
        }

        /// To the right of the last screen, where a window still has the scale of a screen.
        static var origin: NSPoint {
            NSPoint(x: (NSScreen.screens.map(\.frame.maxX).max() ?? 0) + 200, y: 0)
        }
    }

    /// Each method calls the original one, which has its name after the exchange.
    extension NSWindow {
        private func moveAway() {
            if level != QuietWindows.level { level = QuietWindows.level }
            // A sheet follows its window.
            if sheetParent == nil, frame.origin != QuietWindows.origin { setFrameOrigin(QuietWindows.origin) }
        }

        @objc fileprivate func quietMakeKeyAndOrderFront(_ sender: Any?) {
            moveAway()
            quietMakeKeyAndOrderFront(sender)
            moveAway()
        }

        @objc fileprivate func quietOrderFront(_ sender: Any?) {
            moveAway()
            quietOrderFront(sender)
            moveAway()
        }

        @objc fileprivate func quietOrderFrontRegardless() {
            moveAway()
            quietOrderFrontRegardless()
            moveAway()
        }

        @objc fileprivate func quietOrderBack(_ sender: Any?) {
            moveAway()
            quietOrderBack(sender)
            moveAway()
        }

        @objc fileprivate func quietOrder(_ place: NSWindow.OrderingMode, relativeTo other: Int) {
            if place != .out { moveAway() }
            quietOrder(place, relativeTo: other)
            if place != .out { moveAway() }
        }

        @objc fileprivate func quietConstrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }

        /// The next start with a visible window must not look for it out there.
        @objc fileprivate func quietSaveFrame(usingName name: NSWindow.FrameAutosaveName) {}
    }
#endif
