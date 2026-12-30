import ClassAppTriage
import SwiftUI
import TriageKit
import UniformTypeIdentifiers

/// The rules in the settings, as a list to edit.
struct RulesPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.undoManager) private var undoManager
    @State private var selection: Set<EditableRule.ID> = []
    @State private var isResetting = false
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var fileProblem: LocalizedStringResource?

    private var editor: RulesEditor { app.rules.editor }

    var body: some View {
        @Bindable var model = app.rules
        @Bindable var editor = app.rules.editor
        VStack(alignment: .leading, spacing: 10) {
            Text(.Rules.help)
                .font(.callout)
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                list
                Divider()
                buttons
            }
            .background(.background.secondary)
            .clipShape(.rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
        }
        .padding(20)
        .sheet(item: $model.draft) { draft in
            RuleEditor(draft: draft) { perform($0) }
        }
        .modifier(RulesStorageAlert(hasProblem: $editor.hasStorageProblem, isCovered: app.rules.draft != nil))
        .confirmationDialog(Text(.Rules.resetTitle), isPresented: $isResetting) {
            Button(.Rules.reset, role: .destructive) { perform(.replaceAll(.default)) }
            Button(.Rules.cancel, role: .cancel) {}
        } message: {
            Text(.Rules.resetMessage)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .plainText]) { result in
            if case .success(let url) = result { replaceRules { () throws(RulesFileProblem) in try RulesFile(contentsOf: url) } }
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

    private func perform(_ change: RulesChange) { app.rules.perform(change, undoManager: undoManager) }

    // MARK: - The list

    private var list: some View {
        let rows = RuleListRow.rows(of: editor)
        return List(selection: $selection) {
            // The groups are rows of one list, because SwiftUI does not drag a row to another section. The
            // titles are not `moveDisabled`: nothing could then be dropped above them.
            ForEach(rows) { row in
                switch row {
                case .header(let group):
                    Text(group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, group == .important ? 2 : 10)
                        .selectionDisabled()
                case .none:
                    Text(.Rules.none)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                case .rule(let item):
                    RuleRow(rule: item.rule)
                        .accessibilityActions { moveButtons([item.id]) }
                        .tag(item.id)
                }
            }
            .onMove { offsets, index in
                let place = RuleListRow.place(at: index, in: rows)
                perform(.move(Set(offsets.compactMap { rows[$0].ruleID }), to: place.group, at: place.index))
            }
        }
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: EditableRule.ID.self) { ids in
            contextMenu(ids)
        } primaryAction: { ids in
            if ids.count == 1, let id = ids.first { app.rules.edit(id) }
        }
        .onDeleteCommand { delete(selection) }
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard press.modifiers.contains([.option, .command]) else { return .ignored }
            perform(.shift(selection, up: press.key == .upArrow))
            return .handled
        }
        .accessibilityLabel(Text(.Rules.listLabel))
    }

    /// Deletes rules, and selects the next one, so that the keyboard stays where it was.
    private func delete(_ ids: Set<EditableRule.ID>) {
        let all = TriageCategory.allCases.flatMap { editor.rules(in: $0).map(\.id) }
        let last = all.lastIndex(where: ids.contains) ?? 0
        let next = all[last...].first { !ids.contains($0) } ?? all[..<last].last { !ids.contains($0) }
        perform(.remove(ids))
        selection = next.map { [$0] } ?? []
    }

    // MARK: - Commands

    @ViewBuilder private func contextMenu(_ ids: Set<EditableRule.ID>) -> some View {
        if ids.isEmpty {
            Button(.Rules.addRule) { app.rules.draft = RuleDraft() }
        } else {
            Button(.Rules.editRule) { if let id = ids.first { app.rules.edit(id) } }
                .disabled(ids.count != 1)
            Divider()
            moveButtons(ids)
            Divider()
            Button(deleteTitle(ids), role: .destructive) { delete(ids) }
        }
    }

    private func deleteTitle(_ ids: Set<EditableRule.ID>) -> LocalizedStringResource {
        ids.count > 1 ? .Rules.deleteRules(count: ids.count) : .Rules.deleteRule
    }

    @ViewBuilder private func moveButtons(_ ids: Set<EditableRule.ID>) -> some View {
        Button(.Rules.moveUp) { perform(.shift(ids, up: true)) }
            .keyboardShortcut(.upArrow, modifiers: [.option, .command])
            .disabled(!editor.canPerform(.shift(ids, up: true)))
        Button(.Rules.moveDown) { perform(.shift(ids, up: false)) }
            .keyboardShortcut(.downArrow, modifiers: [.option, .command])
            .disabled(!editor.canPerform(.shift(ids, up: false)))
        let groups = Set(ids.compactMap(editor.group))
        Button(.Rules.moveToImportant) { move(ids, to: .important) }
            .disabled(!groups.contains(.routine))
        Button(.Rules.moveToRoutine) { move(ids, to: .routine) }
            .disabled(!groups.contains(.important))
    }

    /// Moves rules to the end of a group. Those that are already there stay in their place.
    private func move(_ ids: Set<EditableRule.ID>, to group: TriageCategory) {
        perform(.move(ids.filter { editor.group(of: $0) != group }, to: group, at: editor.rules(in: group).count))
    }

    private var buttons: some View {
        HStack(spacing: 2) {
            Button {
                app.rules.draft = RuleDraft(group: selection.first.flatMap(editor.group) ?? .routine)
            } label: {
                icon("plus", .Rules.addRule)
            }
            .help(Text(.Rules.addRule))
            Button {
                delete(selection)
            } label: {
                icon("minus", deleteTitle(selection))
            }
            .help(Text(deleteTitle(selection)))
            .disabled(!editor.canPerform(.remove(selection)))
            Button(.Rules.edit) { if let id = selection.first { app.rules.edit(id) } }
                .padding(.leading, 6)
                .disabled(selection.count != 1 || editor.group(of: selection.first!) == nil)
            Spacer()
            fileMenu
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }

    private func icon(_ systemImage: String, _ title: LocalizedStringResource) -> some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.iconOnly)
            .frame(width: 22, height: 20)
            .contentShape(.rect)
    }

    private var fileMenu: some View {
        Menu {
            Button(.Rules.importFile) { isImporting = true }
            Button(.Rules.exportFile) { isExporting = true }
            ShareLink(item: RulesFile(editor.config), preview: SharePreview(Text(.Rules.shareTitle))) {
                Text(.Rules.share)
            }
            Divider()
            Button(.Rules.copyJSON, action: copy)
            Button(.Rules.pasteJSON) {
                let text = NSPasteboard.general.string(forType: .string) ?? ""
                replaceRules { () throws(RulesFileProblem) in try RulesFile(text: text) }
            }
            Divider()
            Button(.Rules.resetDefaults) { isResetting = true }
                .disabled(!editor.canPerform(.replaceAll(.default)))
        } label: {
            icon("ellipsis.circle", .Rules.moreActions)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text(.Rules.moreActions))
    }

    private func copy() {
        guard let text = try? RulesFile(editor.config).text() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Replaces the rules with those of a file, or says why it cannot.
    private func replaceRules(_ read: () throws(RulesFileProblem) -> RulesFile) {
        do {
            perform(.replaceAll(try read().config))
        } catch {
            fileProblem = error.text
        }
    }
}

private struct RuleRow: View {
    let rule: TriageRule

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: rule.name.isEmpty ? String(localized: .Rules.unnamed) : rule.name)
            Text(verbatim: rule.conditions)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .help(rule.conditions)
    }
}

/// A row of the list: the title of a group, one of its rules, or the notice that it has none.
enum RuleListRow: Hashable, Identifiable {
    case header(TriageCategory)
    case rule(EditableRule)
    case none(TriageCategory)

    enum ID: Hashable {
        case header(TriageCategory)
        case rule(EditableRule.ID)
        case none(TriageCategory)
    }

    var id: ID {
        switch self {
        case .header(let group): .header(group)
        case .rule(let rule): .rule(rule.id)
        case .none(let group): .none(group)
        }
    }

    var ruleID: EditableRule.ID? { if case .rule(let rule) = self { rule.id } else { nil } }

    static func rows(of editor: RulesEditor) -> [RuleListRow] {
        TriageCategory.allCases.flatMap { group in
            let rules = editor.rules(in: group)
            return [.header(group)] + (rules.isEmpty ? [.none(group)] : rules.map(Self.rule))
        }
    }

    /// The place in a group of what is dropped before the row at `index`. Above the title of the second
    /// group is the end of the first one.
    static func place(at index: Int, in rows: [RuleListRow]) -> (group: TriageCategory, index: Int) {
        let above = rows.prefix(max(index, 1))
        let header = above.lastIndex { if case .header = $0 { true } else { false } } ?? 0
        guard case .header(let group) = rows[header] else { return (.important, 0) }
        return (group, above[header...].count { $0.ruleID != nil })
    }
}

extension TriageCategory {
    var title: LocalizedStringResource {
        switch self {
        case .important: .Rules.important
        case .routine: .Rules.routine
        }
    }
}

extension RulesFileProblem {
    var text: LocalizedStringResource {
        switch self {
        case .empty: .Rules.problemEmpty
        case .unreadable: .Rules.problemUnreadable
        case .notJSON: .Rules.problemNotJSON
        case .unknownKey(let place): .Rules.problemUnknownKey(place: place)
        case .wrongValue(let place):
            place.isEmpty ? .Rules.problemNoRules : .Rules.problemWrongValue(place: place)
        }
    }
}

extension TriageRule {
    /// What the rule looks for, in words.
    var conditions: String {
        func join(_ values: [some CustomStringConvertible]) -> String {
            values.map(\.description).formatted(.list(type: .or))
        }
        let parts: [(Bool, LocalizedStringResource)] = [
            (labels.isEmpty, .Rules.conditionLabel(values: join(labels))),
            (labelIDs.isEmpty, .Rules.conditionLabelID(values: join(labelIDs))),
            (senders.isEmpty, .Rules.conditionSender(values: join(senders))),
            (senderIDs.isEmpty, .Rules.conditionSenderID(values: join(senderIDs))),
            (summaryPrefixes.isEmpty, .Rules.conditionPrefix(values: join(summaryPrefixes))),
            (summaryContains.isEmpty, .Rules.conditionContains(values: join(summaryContains))),
        ]
        let filled = parts.filter { !$0.0 }.map { String(localized: $0.1) }
        return filled.isEmpty
            ? String(localized: .Rules.noConditions) : filled.formatted(.list(type: .and))
    }
}
