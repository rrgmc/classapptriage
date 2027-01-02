import ClassApp
import ClassAppTriage
import CoreTransferable
import Foundation
import InventedClassApp
import SwiftUI
import Testing
import TriageKit
import UIKit
import UniformTypeIdentifiers

@testable import ClassAppTriageiOS

/// The rules in the settings, their files, and a rule from a message.
@MainActor @Suite(.serialized)
struct RulesTests {
    private let app = TestApp()
    private var rules: RulesModel { app.model.rules }

    private static func rule(_ name: String) -> TriageRule { TriageRule(name: name, senders: [name]) }

    private var names: String {
        TriageCategory.allCases.map { rules.editor.rules(in: $0).map(\.rule.name).joined() }.joined(separator: "|")
    }

    private func file(_ path: String) -> URL {
        URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../\(path)").standardized
    }

    // MARK: - Files

    /// A file of the Mac app, and two of the Android app. What the iPhone writes from them has the same rules.
    @Test(arguments: [
        "apple/TriageKit/Tests/TriageKitTests/Files/rules-apple.json",
        "android/app/src/test/resources/rules-0.8.1.json",
        "android/app/src/test/resources/rules-0.8.1-default.json",
    ])
    func filesOfTheOtherAppsAreImportedAndExported(path: String) async throws {
        rules.editor.perform(.replaceAll(TriageConfig(important: [Self.rule("A")], routine: [])))
        let url = file(path)
        #expect(
            rules.replaceRules(undoManager: nil) { () throws(RulesFileProblem) in try RulesFile(contentsOf: url) } == nil)
        let imported = try RulesFile(contentsOf: url)
        #expect(app.model.services.rules.config == imported.config)
        #expect(rules.editor.config.important.count + rules.editor.config.routine.count >= 4)

        // What the system gets for a file, as the export does. Older systems cannot be asked for it.
        if #available(iOS 18.2, *) {
            let exported = try await RulesFile(rules.editor.config).exported(as: .json)
            #expect(try RulesFile(data: exported) == imported)
            if path.contains("apple") { #expect(try exported == Data(contentsOf: url)) }
        }
        app.remove()
    }

    @Test func aFileThatIsNotForRulesChangesNothing() {
        let before = rules.editor.config
        let url = file("apple/README.md")
        let problem = rules.replaceRules(undoManager: nil) { () throws(RulesFileProblem) in try RulesFile(contentsOf: url) }
        #expect(problem != nil)
        #expect(rules.editor.config == before)
        app.remove()
    }

    // MARK: - The list

    /// Shows the list as the settings do.
    private func showList() throws -> UIWindow {
        rules.editor.perform(
            .replaceAll(TriageConfig(important: [Self.rule("A")], routine: ["B", "C", "D"].map(Self.rule))))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: NavigationStack { RulesScreen() }.environment(app.model))
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func listView(in view: UIView) -> UICollectionView? {
        view as? UICollectionView ?? view.subviews.lazy.compactMap(listView).first
    }

    @Test func aRuleIsMovedDeletedAndBroughtBack() async throws {
        let window = try showList()
        try await until { listView(in: window)?.numberOfSections == 2 }
        let list = try #require(listView(in: window))
        try await until { list.numberOfItems(inSection: 1) == 3 }
        #expect(names == "A|BCD")
        // What the system does when a finger lets go of a row.
        list.dataSource?.collectionView?(list, moveItemAt: IndexPath(item: 2, section: 1), to: IndexPath(item: 0, section: 1))
        try await until { names == "A|DBC" }

        let undoManager = UndoManager()
        let id = rules.editor.rules(in: .important)[0].id
        #expect(rules.perform(.remove([id]), undoManager: undoManager))
        #expect(names == "|DBC")
        undoManager.undo()
        #expect(names == "A|DBC")
        window.isHidden = true
        window.rootViewController = nil
        app.remove()
    }

    // MARK: - From a message

    @Test func aRuleIsMadeFromAMessage() async throws {
        await app.start()
        let message = try #require(app.model.services.library.message(key(1001)))
        #expect(message.triage.category == .important)
        let draft = RuleDraft(from: [message])
        #expect(draft.senders == "Secretaria Inventada" && draft.labels == "Comunicados")
        rules.perform(draft.change, undoManager: nil)
        await app.model.services.library.reload()
        #expect(app.model.services.library.message(key(1001))?.triage.category == .routine)
        app.remove()
    }

    @Test func theEditorOpensOverTheTabs() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        let message = try #require(app.model.services.library.message(key(1001)))
        app.model.screen.ruleDraft = RuleDraft(from: [message])
        try await until { window.sheet != nil }
        app.model.screen.ruleDraft = nil
        try await until { window.sheet == nil }
        window.close()
        app.remove()
    }
}
