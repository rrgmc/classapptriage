import ClassAppTriage
import Foundation

/// A rule while a person edits it, with each list as text.
public struct RuleDraft: Hashable, Sendable, Identifiable {
    public enum Problem: Hashable, Sendable {
        case noName
        case noCondition
        /// An id is not a whole number.
        case invalidID
    }

    /// Names the draft, not the rule.
    public let id = UUID()
    /// The rule that is edited, or nil for a new one.
    public var ruleID: EditableRule.ID?
    public var group: TriageCategory
    public var name = ""
    public var labels = ""
    public var senders = ""
    public var summaryPrefixes = ""
    public var summaryContains = ""
    public var labelIDs = ""
    public var senderIDs = ""

    /// An empty rule.
    public init(group: TriageCategory = .routine) { self.group = group }

    public init(_ rule: TriageRule, id: EditableRule.ID? = nil, group: TriageCategory = .routine) {
        ruleID = id
        self.group = group
        name = rule.name
        labels = ValueList.text(rule.labels)
        senders = ValueList.text(rule.senders)
        summaryPrefixes = ValueList.text(rule.summaryPrefixes)
        summaryContains = ValueList.text(rule.summaryContains)
        labelIDs = ValueList.text(rule.labelIDs.map(String.init))
        senderIDs = ValueList.text(rule.senderIDs.map(String.init))
    }

    /// A new rule for the senders and the labels of the messages. What one of them lacks is left out,
    /// because the rule would then not match that message.
    public init(from messages: [ListedMessage]) {
        func values(_ read: (ListedMessage) -> String?) -> [String] {
            let values = messages.map { read($0)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            if values.contains("") { return [] }
            var seen: Set<String> = []
            return values.filter { seen.insert($0).inserted }
        }
        let senders = values { $0.message.entity?.fullname }
        let labels = values { $0.message.label?.title }
        let name = [senders, labels].filter { !$0.isEmpty }.map { $0.joined(separator: ", ") }
        self.init(TriageRule(name: name.joined(separator: " / "), labels: labels, senders: senders))
    }

    public var rule: TriageRule {
        TriageRule(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            labels: ValueList.values(in: labels),
            labelIDs: ValueList.values(in: labelIDs).compactMap { Int($0) },
            senders: ValueList.values(in: senders),
            senderIDs: ValueList.values(in: senderIDs).compactMap { Int($0) },
            summaryPrefixes: ValueList.values(in: summaryPrefixes),
            summaryContains: ValueList.values(in: summaryContains))
    }

    /// Why the rule cannot be saved yet.
    public var problem: Problem? {
        let rule = rule
        if rule.name.isEmpty { return .noName }
        if (ValueList.values(in: labelIDs) + ValueList.values(in: senderIDs)).contains(where: { Int($0) == nil }) {
            return .invalidID
        }
        return rule.isEmpty ? .noCondition : nil
    }

    /// The change that saves the draft.
    public var change: RulesChange {
        if let ruleID { .update(ruleID, rule, in: group) } else { .add(rule, to: group) }
    }

    // MARK: - Labels

    public func hasLabel(_ title: String) -> Bool {
        ValueList.values(in: labels).contains { foldedText($0) == foldedText(title) }
    }

    /// Adds a label, or takes it away.
    public mutating func toggleLabel(_ title: String) {
        var values = ValueList.values(in: labels)
        if hasLabel(title) {
            values.removeAll { foldedText($0) == foldedText(title) }
        } else {
            values.append(title)
        }
        labels = ValueList.text(values)
    }
}

/// Alternatives in one text field, separated by commas. A value with a comma stands in quotation marks.
enum ValueList {
    static func text(_ values: [String]) -> String {
        values.map { value in
            let isPlain = !value.isEmpty && !value.contains(",") && !value.hasPrefix("\"")
                && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
            return isPlain ? value : "\"\(value.replacing("\"", with: "\"\""))\""
        }.joined(separator: ", ")
    }

    static func values(in text: String) -> [String] {
        var values: [String] = []
        var rest = text[...]
        while !rest.isEmpty {
            if let match = rest.prefixMatch(of: /\s*"((?:[^"]|"")*)"\s*(?:,|$)/) {
                values.append(String(match.1).replacing("\"\"", with: "\""))
                rest = rest[match.range.upperBound...]
            } else {
                let value = rest.prefix { $0 != "," }
                rest = rest[value.endIndex...].dropFirst()
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { values.append(trimmed) }
            }
        }
        return values
    }
}
