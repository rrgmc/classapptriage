import ClassAppTriage
import Foundation
import TriageKit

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

extension RuleDraft.Problem {
    var text: LocalizedStringResource {
        switch self {
        case .noName: .Rules.problemName
        case .noCondition: .Rules.problemCondition
        case .invalidID: .Rules.problemID
        }
    }
}
