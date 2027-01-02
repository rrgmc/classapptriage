import ClassApp
import ClassAppTriage
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@MainActor
@Suite struct RulesTests {
    private let workspace = Workspace()
    private let store: RulesStore
    private let editor: RulesEditor
    private let undo = UndoManager()

    init() throws {
        store = RulesStore(folder: workspace.folder.appending(path: "Rules"))
        func rule(_ name: String) -> TriageRule { TriageRule(name: name, senders: [name]) }
        try store.save(TriageConfig(important: ["A", "B"].map(rule), routine: ["C", "D", "E"].map(rule)))
        editor = RulesEditor(store: store)
        undo.groupsByEvent = false
    }

    /// The names of the rules as "important|routine", from the saved file.
    private var saved: String {
        let config = RulesStore(folder: workspace.folder.appending(path: "Rules")).config
        #expect(config == store.config)
        return [config.important, config.routine].map { $0.map(\.name).joined() }.joined(separator: "|")
    }

    private func id(_ name: String) -> UUID {
        (editor.rules(in: .important) + editor.rules(in: .routine)).first { $0.rule.name == name }!.id
    }

    private func perform(_ change: RulesChange, name: String = "Change") {
        undo.beginUndoGrouping()
        editor.perform(change, undoManager: undo, name: name)
        undo.endUndoGrouping()
    }

    // MARK: - Editing

    @Test func eachChangeIsSavedUndoneAndRedone() {
        let changes: [(RulesChange, String)] = [
            (.add(TriageRule(name: "N", senders: ["N"]), to: .important), "ABN|CDE"),
            (.update(id("C"), TriageRule(name: "X", senders: ["X"]), in: .routine), "AB|XDE"),
            (.update(id("C"), TriageRule(name: "X", senders: ["X"]), in: .important), "ABX|DE"),
            (.remove([id("A"), id("D")]), "B|CE"),
            (.move([id("C")], to: .routine, at: 3), "AB|DEC"),
            (.move([id("E")], to: .routine, at: 0), "AB|ECD"),
            (.move([id("C"), id("E")], to: .routine, at: 2), "AB|DCE"),
            (.move([id("D"), id("A")], to: .important, at: 2), "BAD|CE"),
            (.shift([id("D"), id("E")], up: true), "AB|DEC"),
            (.shift([id("C"), id("D")], up: false), "AB|ECD"),
            (.replaceAll(TriageConfig(routine: [TriageRule(name: "Z", labels: ["Z"])])), "|Z"),
        ]
        for (change, expected) in changes {
            #expect(editor.canPerform(change))
            perform(change, name: "Name")
            #expect(saved == expected)
            #expect(undo.undoActionName == "Name")
            undo.undo()
            #expect(saved == "AB|CDE")
            undo.redo()
            #expect(saved == expected)
            undo.undo()
        }
    }

    @Test func undoKeepsTheIDs() {
        let before = editor.rules(in: .routine)
        perform(.remove([id("D")]))
        undo.undo()
        #expect(editor.rules(in: .routine) == before)
    }

    @Test func aChangeWithoutAnEffectIsNoStepToUndo() {
        let changes: [RulesChange] = [
            .shift([id("A")], up: true), .shift([id("D"), id("E")], up: false), .move([id("C")], to: .routine, at: 1),
            .remove([]), .remove([UUID()]), .replaceAll(store.config), .update(UUID(), TriageRule(), in: .routine),
        ]
        for change in changes {
            #expect(!editor.canPerform(change))
            editor.perform(change, undoManager: undo)
        }
        #expect(!undo.canUndo)
        #expect(saved == "AB|CDE")
    }

    /// Undo brings back every rule, so it must not take back a change that another window made later.
    @Test func aChangeOfAnotherWindowEndsTheUndoOfThisOne() {
        perform(.remove([id("A")]))
        let other = UndoManager()
        editor.perform(.remove([id("B")]), undoManager: other)
        #expect(!undo.canUndo)
        #expect(other.canUndo)
    }

    @Test func rulesThatCannotBeSavedStayAsTheyWere() throws {
        let folder = workspace.folder.appending(path: "Rules")
        try FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)
        #expect(!editor.perform(.remove([id("A")]), undoManager: undo))
        #expect(editor.hasStorageProblem)
        #expect(editor.rules(in: .important).count == 2)
        #expect(!undo.canUndo)
    }

    @Test func aChangeSplitsTheMessagesAgain() async throws {
        let workspace = Workspace()
        let app = workspace.services(.quick(), tokenStore: MemoryTokenStore(InventedServer.signedIn))
        await app.startAndSync()
        #expect(app.library.message(key(1001))?.triage.category == .important)
        let editor = RulesEditor(store: app.rules)
        editor.perform(.add(TriageRule(name: "office", senders: ["secretaria"]), to: .routine))
        for _ in 0..<100 where app.library.message(key(1001))?.triage.rule != "office" {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(app.library.message(key(1001))?.triage.category == .routine)
    }

    // MARK: - Drafts

    @Test func aDraftKeepsTheRule() {
        let rule = TriageRule(
            name: "All", labels: ["Turma, 3º ano", "\"now\"", ""], labelIDs: [7, 9_000_000_000], senders: ["A", " b "],
            senderIDs: [-1], summaryPrefixes: ["x\"y"], summaryContains: ["a, \"b\", c"])
        let draft = RuleDraft(rule, id: id("C"), group: .important)
        #expect(draft.rule == rule)
        #expect(draft.problem == nil)
        #expect(draft.senders == "A, \" b \"")
        perform(draft.change)
        #expect(saved == "ABAll|DE")
    }

    @Test func valuesAreSeparatedByCommas() {
        #expect(ValueList.values(in: " a ,, b c, ") == ["a", "b c"])
        #expect(ValueList.values(in: "\"a, b\", c") == ["a, b", "c"])
        #expect(ValueList.values(in: "\"a, b") == ["\"a", "b"])
        #expect(ValueList.values(in: "\"a\" b, c") == ["\"a\" b", "c"])
    }

    @Test func aDraftNeedsANameAndACondition() {
        var draft = RuleDraft()
        #expect(draft.problem == .noName)
        draft.name = "Name"
        #expect(draft.problem == .noCondition)
        draft.labelIDs = "12, abc"
        #expect(draft.problem == .invalidID)
        draft.labelIDs = "12"
        #expect(draft.problem == nil)
        draft.name = "  "
        #expect(draft.problem == .noName)
    }

    @Test func labelsAreSwitchedOnAndOff() {
        var draft = RuleDraft(TriageRule(name: "a", labels: ["alimentacao", "Other"]))
        #expect(draft.hasLabel("Alimentação"))
        draft.toggleLabel("Alimentação")
        #expect(draft.labels == "Other")
        draft.toggleLabel("Turma, 3º ano")
        #expect(draft.rule.labels == ["Other", "Turma, 3º ano"])
    }

    // MARK: - Rules from messages

    private func listed(_ id: Int, sender: String?, label: String?) -> ListedMessage {
        ListedMessage(
            key: key(id),
            message: Message(
                id: id, entity: sender.map { Entity(id: 7, fullname: $0) }, label: label.map { MessageLabel(title: $0) }),
            isRead: false, triage: TriageResult(category: .important), hasDetail: false)
    }

    @Test func aRuleFromAMessageHasItsSenderAndLabel() {
        let message = listed(1, sender: "Silva, Ana", label: "Avisos")
        let draft = RuleDraft(from: [message])
        #expect(draft.group == .routine)
        #expect(draft.ruleID == nil)
        #expect(draft.rule == TriageRule(name: "Silva, Ana / Avisos", labels: ["Avisos"], senders: ["Silva, Ana"]))
        #expect(draft.rule.matches(message.message))
    }

    @Test func aRuleFromSeveralMessagesMatchesAllOfThem() {
        let messages = [
            listed(1, sender: "Ana", label: "Avisos"), listed(2, sender: "Beto", label: nil),
            listed(3, sender: "Ana", label: "Avisos"),
        ]
        let draft = RuleDraft(from: messages)
        #expect(draft.rule == TriageRule(name: "Ana, Beto", senders: ["Ana", "Beto"]))
        #expect(messages.allSatisfy { draft.rule.matches($0.message) })
        #expect(RuleDraft(from: [listed(4, sender: nil, label: nil)]).problem == .noName)
    }

    // MARK: - Files

    @Test func aRealFileOfTheAndroidAppIsRead() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../android/app/src/test/resources/rules-0.8.1.json").standardized
        let file = try RulesFile(contentsOf: url)
        #expect(file.config.important.count == 2)
        #expect(file.config.important[1].senderIDs == [9_000_000_000])
        #expect(try RulesFile(text: file.text()) == file)
        perform(.replaceAll(file.config))
        #expect(store.config == file.config)
        // Every rule of the file can be edited without losing anything.
        for rule in file.config.important + file.config.routine { #expect(RuleDraft(rule).rule == rule) }
    }

    /// The files `rules-0.8.1.json` of the Android app and `rules-apple.json` of the Mac and the iPhone have these rules.
    private var rulesOfTheFiles: TriageConfig {
        TriageConfig(
            important: [
                TriageRule(name: "urgent \"now\"", summaryContains: ["urgente", "atenção"]),
                TriageRule(
                    name: "", labels: ["Direção"], labelIDs: [7], senders: ["Secretaria"], senderIDs: [9_000_000_000],
                    summaryPrefixes: ["Reunião"], summaryContains: ["pais"]),
            ],
            routine: [TriageRule(name: "sem campos"), TriageRule(name: "meals", labels: ["Alimentação", "Lanche"])])
    }

    private var tests: URL { URL(filePath: #filePath).deletingLastPathComponent() }

    /// The Android app writes these files: see `RulesFileTest.kt`.
    @Test func filesOfTheAndroidAppHaveTheSameRules() throws {
        let folder = tests.appending(path: "../../../../android/app/src/test/resources").standardized
        #expect(try RulesFile(contentsOf: folder.appending(path: "rules-0.8.1.json")).config == rulesOfTheFiles)
        #expect(try RulesFile(contentsOf: folder.appending(path: "rules-0.8.1-default.json")).config == .default)
    }

    /// The Mac and the iPhone run this test, so both write the same file, byte for byte.
    @Test func theMacAndTheIPhoneWriteTheSameFile() throws {
        let url = tests.appending(path: "Files/rules-apple.json")
        #expect(try RulesFile(rulesOfTheFiles).text() == String(contentsOf: url, encoding: .utf8))
        #expect(try RulesFile(contentsOf: url).config == rulesOfTheFiles)
    }

    /// The Android app refuses a file with a key that it does not know.
    @Test func aFileHasOnlyTheKeysOfTheFormat() throws {
        let rules = try #require(
            JSONSerialization.jsonObject(with: RulesFile(rulesOfTheFiles).data()) as? [String: [[String: Any]]])
        #expect(Set(rules.keys) == ["important", "routine"])
        #expect(
            Set(rules.values.joined().flatMap(\.keys)) == [
                "name", "labels", "labelIds", "senders", "senderIds", "summaryPrefixes", "summaryContains",
            ])
    }

    @Test(arguments: [
        ("", RulesFileProblem.empty),
        (" \n", .empty),
        ("hello", .notJSON),
        ("{\"routine\": [", .notJSON),
        ("[]", .wrongValue(place: "")),
        ("{\"rotina\": []}", .unknownKey(place: "rotina")),
        ("{\"labels\": []}", .unknownKey(place: "labels")),
        ("{\"routine\": [{}, {\"sender\": []}]}", .unknownKey(place: "routine[2].sender")),
        ("{\"routine\": [{\"labels\": \"a\"}]}", .wrongValue(place: "routine[1].labels")),
        ("{\"routine\": [{\"labels\": null}]}", .wrongValue(place: "routine[1].labels")),
        ("{\"important\": [{\"labelIds\": [1, 1.5]}]}", .wrongValue(place: "")),
    ])
    func anInvalidFileSaysWhy(text: String, problem: RulesFileProblem) {
        #expect(throws: problem) { try RulesFile(text: text) }
    }

    @Test func aMissingFileIsUnreadable() {
        #expect(throws: RulesFileProblem.unreadable) { try RulesFile(contentsOf: workspace.folder.appending(path: "no")) }
    }

    // MARK: - Labels

    @Test func labelsAreKeptForUseWithoutAConnection() async {
        let server = InventedServer.quick()
        let tokens = MemoryTokenStore(InventedServer.signedIn)
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        let labels = LabelCatalog(services: app)
        await labels.load()
        let expected = [
            "Alimentação", "Comunicados", "Eventos", "Events", "Grade 4", "Meals", "School News", "Turma do 3º ano",
        ]
        #expect(labels.titles == expected)

        server.behavior.isOffline = true
        let again = workspace.services(server, tokenStore: tokens)
        await again.startAndSync()
        let stored = LabelCatalog(services: again)
        await stored.load()
        #expect(stored.titles == expected)
    }
}
