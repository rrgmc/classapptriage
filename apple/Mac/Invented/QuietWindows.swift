#if DEBUG
    import AppKit

    /// Opens every window outside the screens and never takes the focus, so that tests and pictures do not
    /// disturb the person who works on this Mac. It is on for tests and for `--picture`, and with `--quiet`.
    ///
    /// AppKit moves a window back to the screen when it shows it and when it opens a sheet, and SwiftUI shows
    /// windows by itself. So this replaces the methods of `NSWindow` that do it, in debug builds only. A low
    /// window level hides nothing: the system draws even the lowest one in front of the desktop picture.
    enum QuietWindows {
        static let isOn =
            (InventedMode.isTesting || PictureMode.isOn || InventedMode.has("--quiet"))
            && !InventedMode.has("--show-windows")

        static func prepare() {
            guard isOn else { return }
            // The system activates an app at its start, also one without a Dock icon.
            NSApp.setActivationPolicy(.prohibited)
            exchange(
                NSApplication.self,
                [
                    (#selector(NSApplication.activate as (NSApplication) -> () -> Void), #selector(NSApplication.quietActivateAlone)),
                    (#selector(NSApplication.activate(ignoringOtherApps:)), #selector(NSApplication.quietActivate(ignoringOtherApps:))),
                ])
            exchange(
                NSWindow.self,
                [
                    (#selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.quietMakeKeyAndOrderFront(_:))),
                    (#selector(NSWindow.orderFront(_:)), #selector(NSWindow.quietOrderFront(_:))),
                    (#selector(NSWindow.orderFrontRegardless), #selector(NSWindow.quietOrderFrontRegardless)),
                    (#selector(NSWindow.orderBack(_:)), #selector(NSWindow.quietOrderBack(_:))),
                    (#selector(NSWindow.order(_:relativeTo:)), #selector(NSWindow.quietOrder(_:relativeTo:))),
                    (#selector(NSWindow.constrainFrameRect(_:to:)), #selector(NSWindow.quietConstrainFrameRect(_:to:))),
                    (#selector(NSWindow.setFrameOrigin(_:)), #selector(NSWindow.quietSetFrameOrigin(_:))),
                    (#selector(NSWindow.setFrame(_:display:)), #selector(NSWindow.quietSetFrame(_:display:))),
                    (#selector(NSWindow.saveFrame(usingName:)), #selector(NSWindow.quietSaveFrame(usingName:))),
                ])
        }

        private static func exchange(_ type: AnyClass, _ methods: [(Selector, Selector)]) {
            for (old, new) in methods {
                guard let old = class_getInstanceMethod(type, old), let new = class_getInstanceMethod(type, new) else {
                    assertionFailure("AppKit has no method \(old)")
                    continue
                }
                method_exchangeImplementations(old, new)
            }
        }

        /// Draws a window as if it had the focus, which it never takes.
        static func lookActive(_ window: NSWindow) async {
            exchange(NSApplication.self, [(#selector(getter: NSApplication.isActive), #selector(NSApplication.pictureIsActive))])
            exchange(
                NSWindow.self,
                [
                    (#selector(getter: NSWindow.isKeyWindow), #selector(NSWindow.pictureIsActive)),
                    (#selector(getter: NSWindow.isMainWindow), #selector(NSWindow.pictureIsActive)),
                ])
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
            NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: window)
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            window.becomeMain()
            window.becomeKey()
            try? await Task.sleep(for: .milliseconds(500))
        }

        /// Lets one corner of a window touch the screen, one point wide. The system takes no picture of a window
        /// that is outside the screens.
        static func prepareForPicture(_ window: NSWindow) async {
            guard isOn, let screen = NSScreen.screens.first?.frame else { return }
            cornerWindow = window
            window.setFrameOrigin(NSPoint(x: screen.maxX - 1, y: screen.minY - window.frame.height + 1))
            try? await Task.sleep(for: .milliseconds(200))
        }

        /// The window that `prepareForPicture` moved.
        fileprivate static weak var cornerWindow: NSWindow?

        /// To the right of the last screen, where a window still has the scale of a screen.
        static var origin: NSPoint {
            NSPoint(x: (NSScreen.screens.map(\.frame.maxX).max() ?? 0) + 200, y: 0)
        }
    }

    extension NSApplication {
        @objc fileprivate func quietActivateAlone() {}
        @objc fileprivate func quietActivate(ignoringOtherApps flag: Bool) {}
        @objc fileprivate func pictureIsActive() -> Bool { true }
    }

    /// Each method calls the original one, which has its name after the exchange.
    extension NSWindow {
        @objc fileprivate func pictureIsActive() -> Bool { true }

        /// A sheet follows its window.
        private var staysAway: Bool { sheetParent == nil && QuietWindows.cornerWindow != self }

        private func moveAway() {
            if staysAway, frame.origin != QuietWindows.origin { setFrameOrigin(QuietWindows.origin) }
        }

        @objc fileprivate func quietSetFrameOrigin(_ point: NSPoint) {
            quietSetFrameOrigin(staysAway ? QuietWindows.origin : point)
        }

        @objc fileprivate func quietSetFrame(_ frame: NSRect, display: Bool) {
            quietSetFrame(staysAway ? NSRect(origin: QuietWindows.origin, size: frame.size) : frame, display: display)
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
