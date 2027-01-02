import ClassAppTriage
import SwiftUI
import TriageKit
import UIKit
import UniformTypeIdentifiers

/// The way to the rules, in the settings.
struct RulesSection: View {
    var body: some View {
        Section { NavigationLink { RulesScreen() } label: { Text(.Rules.listTitle) } }
    }
}

/// The rules: a tap edits one, a swipe deletes it, and *Edit* shows the handles to move them.
struct RulesScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.undoManager) private var undoManager
    @State private var ownUndoManager = UndoManager()
    /// What the bar at the bottom can take back, and the rules after it. The bar leaves when they change again.
    @State private var undone: (text: LocalizedStringResource, config: TriageConfig)?
    @State private var isResetting = false
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var fileProblem: LocalizedStringResource?

    private var editor: RulesEditor { app.rules.editor }
    private var undo: UndoManager { undoManager ?? ownUndoManager }

    var body: some View {
        @Bindable var model = app.rules
        @Bindable var editor = app.rules.editor
        List {
            ForEach(TriageCategory.allCases, id: \.self) { group in
                Section {
                    rules(of: group)
                } header: {
                    Text(group.title)
                } footer: {
                    if group == TriageCategory.allCases.last { Text(.Rules.help) }
                }
            }
        }
        .animation(.default, value: editor.config)
        .navigationTitle(Text(.Rules.listTitle))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) { fileMenu }
            ToolbarItem(placement: .topBarTrailing) {
                Button(.Rules.addRule, systemImage: "plus") { model.draft = RuleDraft() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let undone, undone.config == editor.config { RulesUndoBar(text: undone.text) { undo.undo() } }
        }
        .sheet(item: $model.draft) { draft in
            RuleEditor(draft: draft) { perform($0) }
        }
        .modifier(RulesStorageAlert(hasProblem: $editor.hasStorageProblem, isCovered: app.rules.draft != nil))
        .confirmationDialog(Text(.Rules.resetTitle), isPresented: $isResetting, titleVisibility: .visible) {
            Button(.Rules.reset, role: .destructive) { perform(.replaceAll(.default)) }
            Button(.Rules.cancel, role: .cancel) {}
        } message: {
            Text(.Rules.resetMessage)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .plainText]) { result in
            switch result {
            case .success(let url): replaceRules { () throws(RulesFileProblem) in try RulesFile(contentsOf: url) }
            case .failure: fileProblem = RulesFileProblem.unreadable.text
            }
        }
        .fileExporter(
            isPresented: $isExporting, item: RulesFile(editor.config), contentTypes: [.json],
            defaultFilename: RulesFile.name
        ) { result in
            if case .failure = result { fileProblem = .Rules.problemExport }
        }
        .alert(
            Text(.Rules.problemFile),
            isPresented: Binding { fileProblem != nil } set: { if !$0 { fileProblem = nil } }, presenting: fileProblem
        ) { _ in
        } message: { problem in
            Text(plain: problem)
        }
    }

    // MARK: - The list

    @ViewBuilder private func rules(of group: TriageCategory) -> some View {
        let rules = editor.rules(in: group)
        if rules.isEmpty { Text(.Rules.none).foregroundStyle(.secondary) }
        ForEach(rules) { item in
            Button { app.rules.edit(item.id) } label: { RuleRow(rule: item.rule) }
                .contextMenu {
                    Button(.Rules.editRule, systemImage: "pencil") { app.rules.edit(item.id) }
                    Divider()
                    moveButtons(item.id, in: group)
                    Divider()
                    Button(.Rules.deleteRule, systemImage: "trash", role: .destructive) { perform(.remove([item.id])) }
                }
                .accessibilityActions { moveButtons(item.id, in: group) }
        }
        // A rule goes to the other group with its menu or in the editor: SwiftUI drags no row to another section.
        .onMove { offsets, index in perform(.move(Set(offsets.map { rules[$0].id }), to: group, at: index)) }
        .onDelete { offsets in perform(.remove(Set(offsets.map { rules[$0].id }))) }
    }

    @ViewBuilder private func moveButtons(_ id: EditableRule.ID, in group: TriageCategory) -> some View {
        Button(.Rules.moveUp, systemImage: "arrow.up") { perform(.shift([id], up: true)) }
            .disabled(!editor.canPerform(.shift([id], up: true)))
        Button(.Rules.moveDown, systemImage: "arrow.down") { perform(.shift([id], up: false)) }
            .disabled(!editor.canPerform(.shift([id], up: false)))
        let other: TriageCategory = group == .important ? .routine : .important
        Button(
            other == .important ? .Rules.moveToImportant : .Rules.moveToRoutine, systemImage: "arrow.left.arrow.right"
        ) { perform(.move([id], to: other, at: editor.rules(in: other).count)) }
    }

    // MARK: - Commands

    private func perform(_ change: RulesChange) {
        if app.rules.perform(change, undoManager: undo), let text = change.undoneText { undone = (text, editor.config) }
    }

    /// Replaces the rules with those of a file, or says why it cannot.
    private func replaceRules(_ read: () throws(RulesFileProblem) -> RulesFile) {
        let before = editor.config
        if let problem = app.rules.replaceRules(undoManager: undo, with: read) {
            fileProblem = problem
        } else if editor.config != before {
            undone = (.Rules.replaced, editor.config)
        }
    }

    private var fileMenu: some View {
        Menu(.Rules.moreActions, systemImage: "ellipsis") {
            Button(.Rules.importFile, systemImage: "square.and.arrow.down") { isImporting = true }
            Button(.Rules.exportFile, systemImage: "folder") { isExporting = true }
            ShareLink(item: RulesFile(editor.config), preview: SharePreview(Text(.Rules.shareTitle))) {
                Label(.Rules.share, systemImage: "square.and.arrow.up")
            }
            Divider()
            Button(.Rules.copyJSON, systemImage: "document.on.document") {
                if let text = try? RulesFile(editor.config).text() { UIPasteboard.general.string = text }
            }
            Button(.Rules.pasteJSON, systemImage: "document.on.clipboard") {
                let text = UIPasteboard.general.string ?? ""
                replaceRules { () throws(RulesFileProblem) in try RulesFile(text: text) }
            }
            Divider()
            Button(.Rules.resetDefaults, systemImage: "arrow.counterclockwise", role: .destructive) { isResetting = true }
                .disabled(!editor.canPerform(.replaceAll(.default)))
        }
    }
}

extension RulesChange {
    /// What the bar says after a change that takes something away. The others are easy to see and to take back.
    fileprivate var undoneText: LocalizedStringResource? {
        switch self {
        case .remove: .Rules.deleted
        case .replaceAll: .Rules.replaced
        case .add, .update, .move, .shift: nil
        }
    }
}

/// Says what was done to the rules, and takes it back. It stays until the next change.
private struct RulesUndoBar: View {
    let text: LocalizedStringResource
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text(text)
            Button(.Rules.undo, action: undo).fontWeight(.semibold)
        }
        // The bar stays over the list, so like the demo bar it does not grow without end.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.bottom, 8)
        .onAppear { AccessibilityNotification.Announcement(String(localized: text)).post() }
    }
}

private struct RuleRow: View {
    let rule: TriageRule

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: rule.name.isEmpty ? String(localized: .Rules.unnamed) : rule.name)
                .foregroundStyle(Color.primary)
            Text(verbatim: rule.conditions)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
