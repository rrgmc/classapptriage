import Foundation
import InventedClassApp
import SwiftUI
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// An app of its own, with an invented server and an empty folder.
@MainActor
struct TestApp {
    let server: InventedServer
    let environment: TriageEnvironment
    let model: AppModel
    /// Changes are only sent when a test moves this clock, or syncs.
    let clock = InventedClock()
    private let folder = URL.temporaryDirectory.appending(path: "tests-\(UUID().uuidString)")

    /// The server answers at once, unless `behavior` says something else.
    init(
        _ behavior: InventedServer.Behavior = .quick, signedIn: Bool = true, tokenStore: (any TokenStore)? = nil
    ) {
        server = InventedServer(behavior: behavior)
        environment = server.environment(
            folder: folder, defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
            tokenStore: tokenStore ?? MemoryTokenStore(signedIn ? InventedServer.signedIn : nil), clock: clock)
        model = AppModel(environment: environment)
    }

    /// The app after iOS ended it and the person opened it again, with the same data and server. The clock of the old
    /// one stands still, so it does nothing anymore.
    func restarted(after seconds: TimeInterval) -> AppModel {
        var environment = environment
        environment.clock = InventedClock(now: clock.now.addingTimeInterval(seconds))
        return AppModel(environment: environment)
    }

    /// Starts and waits for the first sync.
    func start() async {
        await model.services.start()
        await sync()
    }

    /// Waits for the running sync, and shows what it brought.
    func sync() async {
        await model.services.sync.waitUntilDone()
        await model.services.library.reload()
        model.screen.followLibrary()
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: folder.lastPathComponent)
        try? FileManager.default.removeItem(at: folder)
    }
}

extension InventedServer.Behavior {
    static var quick: Self {
        var behavior = Self()
        behavior.delay = .zero
        return behavior
    }
}

struct TookTooLong: Error {}

/// Lets the app work until `condition` is true. It gives up after a minute: in CI, a sync can take more
/// than 10 seconds while many tests run at once.
@MainActor
func until(_ condition: () -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(60)
    while !condition() {
        if ContinuousClock.now > end { throw TookTooLong() }
        try await Task.sleep(for: .milliseconds(10))
    }
}

func key(_ messageID: Int, inbox: Int = InventedContent.inboxIDs[0]) -> MessageKey {
    MessageKey(inboxID: inbox, messageID: messageID)
}

/// The tabs of an app in a window of any size, such as one that no simulator has.
@MainActor
final class TestWindow {
    enum Width {
        /// As on most iPhones: one thing after the other.
        case narrow
        /// As on a large iPhone that lies on its side: the list and the message side by side.
        case wide

        var size: CGSize { self == .narrow ? CGSize(width: 375, height: 667) : CGSize(width: 932, height: 430) }
    }

    private let window: UIWindow
    private let controller: UIViewController

    init(_ app: TestApp, _ width: Width, textSize: UIContentSizeCategory = .large) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        controller = UIHostingController(rootView: MainScreen(screen: app.model.screen).environment(app.model))
        controller.traitOverrides.preferredContentSizeCategory = textSize
        window.rootViewController = controller
        resize(width)
        window.isHidden = false
    }

    func resize(_ width: Width) {
        controller.traitOverrides.horizontalSizeClass = width == .narrow ? .compact : .regular
        window.frame = CGRect(origin: .zero, size: width.size)
        window.layoutIfNeeded()
    }

    /// What covers the tabs, such as Quick Look.
    var cover: UIViewController? { controller.presentedViewController }

    /// Covers the whole window, so that UIKit takes the tabs out of it.
    func presentCover() {
        let cover = UIViewController()
        cover.modalPresentationStyle = .fullScreen
        controller.present(cover, animated: false)
    }

    func dismissCover() { controller.dismiss(animated: false) }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }

    /// Lets the views follow what changed.
    func update() async throws {
        try await Task.sleep(for: .milliseconds(20))
        window.layoutIfNeeded()
    }

    private func views<View: UIView>(_ type: View.Type, in view: UIView) -> [View] {
        if view.isHidden { return [] }
        return ((view as? View).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }

    /// The list, if it is on the screen.
    var list: UIView? { views(UICollectionView.self, in: window).first { isVisible($0) } }
    /// What scrolls the open message, if it is on the screen.
    var message: UIScrollView? {
        views(UIScrollView.self, in: window).first { !($0 is UICollectionView || $0 is UITextView) && isVisible($0) }
    }
    var texts: [UITextView] { message.map { views(UITextView.self, in: $0) } ?? [] }

    private func isVisible(_ view: UIView) -> Bool {
        view.convert(view.bounds, to: window).intersection(window.bounds).width > 100
    }

    /// What covers the tabs, such as a sheet.
    var sheet: UIViewController? {
        func shown(by controller: UIViewController) -> UIViewController? {
            controller.presentedViewController ?? controller.children.lazy.compactMap(shown).first
        }
        return shown(by: controller)
    }

    private var collection: UICollectionView? { views(UICollectionView.self, in: window).first { isVisible($0) } }

    /// The rows that the list shows now.
    var rowCount: Int {
        collection.map { list in (0..<list.numberOfSections).reduce(0) { $0 + list.numberOfItems(inSection: $1) } } ?? 0
    }
    var isEditing: Bool { collection?.isEditing == true }

    /// Does what a finger on a row does.
    func tapRow(_ row: Int) throws {
        let list = try #require(collection)
        let path = IndexPath(item: row, section: 0)
        guard list.delegate?.collectionView?(list, shouldSelectItemAt: path) != false else { return }
        list.selectItem(at: path, animated: false, scrollPosition: [])
        list.delegate?.collectionView?(list, didSelectItemAt: path)
        // UIKit has no such action during a selection.
        if !list.isEditing { list.delegate?.collectionView?(list, performPrimaryActionForItemAt: path) }
    }

    /// Does what the back button does.
    func goBack() throws {
        func navigation(in controller: UIViewController) -> [UINavigationController] {
            ((controller as? UINavigationController).map { [$0] } ?? []) + controller.children.flatMap(navigation)
        }
        let pushed = try #require(navigation(in: controller).first { $0.viewControllers.count > 1 })
        pushed.popViewController(animated: false)
    }
}
