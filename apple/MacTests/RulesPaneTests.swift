import AppKit
import ClassAppTriage
import InventedClassApp
import SwiftUI
import Testing
import TriageKit

@testable import ClassAppTriageMac

/// The list of rules in a window that is never shown.
@MainActor
struct RulesPaneTests {
    private let app = TestApp()
    private let window: NSWindow
    private var editor: RulesEditor { app.model.rules.editor }

    init() throws {
        app.model.rules.editor.perform(
            .replaceAll(TriageConfig(important: [Self.rule("A")], routine: ["B", "C", "D"].map(Self.rule))))
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RulesPane().environment(app.model))
        window.layoutIfNeeded()
    }

    private static func rule(_ name: String) -> TriageRule { TriageRule(name: name, senders: [name]) }

    private var names: String {
        [TriageCategory.important, .routine].map { editor.rules(in: $0).map(\.rule.name).joined() }
            .joined(separator: "|")
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func table() async throws -> NSTableView {
        func find(_ view: NSView) -> NSTableView? {
            view as? NSTableView ?? view.subviews.lazy.compactMap(find).first
        }
        try await waitFor { window.contentView.flatMap(find)?.numberOfRows == 6 }
        return try #require(window.contentView.flatMap(find))
    }

    /// Drops the rule in `row` above another row, with the calls that AppKit makes for a drag.
    private func drag(row: Int, above target: Int) async throws -> NSDragOperation {
        let table = try #require(try await table() as? NSOutlineView)
        let source = try #require(table.dataSource)
        let item = try #require(table.item(atRow: row))
        let pasteboard = NSPasteboard(name: .init("rules-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([try #require(source.outlineView?(table, pasteboardWriterForItem: item))])
        source.outlineView?(table, draggingSession: NSDraggingSession(), willBeginAt: .zero, forItems: [item])
        let drag = Drag(pasteboard: pasteboard, source: table, window: window)
        let operation = source.outlineView?(table, validateDrop: drag, proposedItem: nil, proposedChildIndex: target)
        _ = source.outlineView?(table, acceptDrop: drag, item: nil, childIndex: target)
        try await Task.sleep(for: .milliseconds(100))
        return operation ?? []
    }

    private func press(_ character: Int, code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws {
        let text = String(UnicodeScalar(UInt32(character))!)
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
                isARepeat: false, keyCode: code))
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
    }

    /// Presses a key until the list takes it. After a change, the list ignores keys until SwiftUI has updated
    /// it, which takes longer on a busy Mac. A key that the list takes has its effect at once.
    private func press(_ character: Int, code: UInt16, until condition: () -> Bool) async throws {
        for _ in 0..<100 {
            try press(character, code: code)
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Selects a rule and gives the list the keyboard.
    private func select(row: Int) async throws {
        let table = try await table()
        table.selectRowIndexes([row], byExtendingSelection: false)
        window.makeFirstResponder(table)
        try await Task.sleep(for: .milliseconds(100))
    }

    // The rows are: the title Important, A, the title Routine, B, C, D.

    @Test(arguments: [
        (4, 3, "A|CBD"), (3, 6, "A|CDB"), (4, 1, "CA|BD"), (4, 2, "AC|BD"), (1, 3, "|ABCD"), (1, 6, "|BCDA"),
        (5, 0, "DA|BC"),
    ])
    func rulesAreDraggedWithinAndBetweenTheGroups(row: Int, target: Int, expected: String) async throws {
        #expect(try await drag(row: row, above: target) == .move)
        try await waitFor { names == expected }
        #expect(names == expected)
        window.undoManager?.undo()
        #expect(names == "A|BCD")
        app.remove()
    }

    @Test func theKeyboardMovesDeletesAndOpensRules() async throws {
        try await select(row: 3)
        try press(NSDownArrowFunctionKey, code: 125, [.option, .command, .function, .numericPad])
        try await waitFor { names == "A|CBD" }
        #expect(names == "A|CBD")
        #expect(window.undoManager?.undoActionName == String(localized: .Rules.undoMove))
        window.undoManager?.undo()
        #expect(names == "A|BCD")

        try await press(0x7F, code: 51) { names != "A|BCD" }
        #expect(names == "A|CD")
        // The next rule is now selected.
        try await press(0x0D, code: 36) { app.model.rules.draft != nil }
        #expect(app.model.rules.draft?.name == "C")
        #expect(app.model.rules.draft?.group == .routine)
        window.undoManager?.undo()
        #expect(names == "A|BCD")
        app.remove()
    }

    @Test func aGroupWithoutRulesSaysSo() {
        editor.perform(.replaceAll(TriageConfig(routine: [Self.rule("B")])))
        let rows = RuleListRow.rows(of: editor)
        #expect(rows.count == 4)
        #expect(rows[1] == .none(.important))
        #expect((0...4).map { RuleListRow.place(at: $0, in: rows).group == .important } == [true, true, true, false, false])
        #expect(RuleListRow.place(at: 4, in: rows).index == 1)
        app.remove()
    }

    @Test func theSummaryOfTheConditions() {
        #expect(TriageRule(name: "a").conditions == String(localized: .Rules.noConditions))
        let conditions = TriageRule(name: "a", labels: ["x"], senders: ["y", "z"]).conditions
        for word in ["x", "y", "z"] { #expect(conditions.contains(word)) }
    }
}

/// What AppKit says about a drag.
private final class Drag: NSObject, NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    let draggingSource: Any?
    let draggingDestinationWindow: NSWindow?

    init(pasteboard: NSPasteboard, source: Any, window: NSWindow) {
        draggingPasteboard = pasteboard
        draggingSource = source
        draggingDestinationWindow = window
    }

    var draggingSourceOperationMask: NSDragOperation { .every }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
