import ClassApp
import SwiftUI
import TriageKit

enum PollsFeature {
    static let isAvailable = true
}

/// The polls of the open message.
struct PollsSection: View {
    let window: MainWindowModel
    let message: ListedMessage

    var body: some View {
        if message.message.surveysCount > 0 {
            PollsView(window: window, polls: window.services.polls.polls(of: message.key))
        }
    }
}

private struct PollsView: View {
    let window: MainWindowModel
    let polls: MessagePolls

    /// The polls are loaded again when one of these changes.
    private struct Occasion: Equatable {
        var isOnline: Bool
        var isSignedIn: Bool
    }

    private var isSignedIn: Bool { window.services.account.state == .signedIn }

    var body: some View {
        Group {
            if let known = polls.polls, !known.isEmpty {
                ForEach(known) { PollCard(poll: $0, polls: polls) }
                PollsStatus(window: window, polls: polls, isOpen: known.contains { $0.remaining > 0 })
            } else if polls.polls != nil {
                // The list of messages promised a poll.
                MissingPartNotice(part: .known(.poll), key: polls.key, opensWeb: !window.isDemo)
            } else if polls.isLoading || polls.problem == nil {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            } else {
                MissingPolls(window: window, polls: polls)
            }
        }
        .task(id: Occasion(isOnline: polls.isOnline, isSignedIn: isSignedIn)) { polls.load() }
    }
}

/// Stands in for polls that are not on this device.
private struct MissingPolls: View {
    let window: MainWindowModel
    let polls: MessagePolls
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(polls.isOnline ? .Polls.loadFailed : .Polls.loadOffline, systemImage: MessageIcon.poll.systemImage)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if window.services.account.state != .signedIn {
                    Button(.Reader.signIn) { window.isSigningIn = true }
                } else {
                    Button(.Polls.reload) { polls.load() }
                }
                Button(.Reader.openInWeb) { openURL(polls.key.webURL) }
                    .disabled(window.isDemo)
            }
        }
    }
}

/// A poll with its options, the own answer and the deadline.
private struct PollCard: View {
    let poll: Poll
    let polls: MessagePolls
    @State private var selected: Int?
    @State private var isAsking = false

    private var selectedOption: PollOption? { poll.options.first { $0.id == selected && !poll.chosen.contains($0.id) } }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if poll.maxChoices > 1, poll.remaining > 0 {
                    Text(.Polls.remaining(count: poll.remaining))
                        .foregroundStyle(.secondary)
                }
                if poll.remaining > 0 { openOptions } else { ForEach(poll.options) { closedOption($0) } }
                if let status {
                    Text(plain: status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        } label: {
            Label { Text(verbatim: poll.name) } icon: { Image(systemName: MessageIcon.poll.systemImage) }
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
        .alert(Text(.Polls.confirmTitle), isPresented: $isAsking, presenting: selectedOption) { option in
            Button(.Polls.send) { polls.answer(poll.id, with: option.id) }
            Button(.Account.cancel, role: .cancel) {}
        } message: { option in
            Text(plain: .Polls.confirmMessage(answer: option.value))
        }
    }

    @ViewBuilder private var openOptions: some View {
        ForEach(poll.options.filter { poll.chosen.contains($0.id) }) { ownAnswer($0) }
        Picker(selection: $selected) {
            ForEach(poll.options.filter { !poll.chosen.contains($0.id) }) { option in
                Text(verbatim: option.value).tag(option.id as Int?)
            }
        } label: {
            Text(verbatim: poll.name)
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        .disabled(!polls.canAnswer)
        Button(.Polls.sendAndAsk) { isAsking = true }
            .disabled(selectedOption.map { !polls.canAnswer(poll, with: $0.id) } ?? true)
    }

    @ViewBuilder private func closedOption(_ option: PollOption) -> some View {
        if poll.chosen.contains(option.id) { ownAnswer(option) } else {
            Label { Text(verbatim: option.value) } icon: { Image(systemName: "circle") }
                .foregroundStyle(.secondary)
        }
    }

    private func ownAnswer(_ option: PollOption) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: option.value).fontWeight(.medium)
                Text(.Polls.yourAnswer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
    }

    private var status: LocalizedStringResource? {
        let deadline = poll.deadlineText()
        if poll.deleted { return .Polls.deleted }
        if poll.expired { return deadline.map { .Polls.closedOn(date: $0) } ?? .Polls.closed }
        return deadline.map { .Polls.deadline(date: $0) }
    }
}

/// What happened to the last answer, or why no answer is possible now.
private struct PollsStatus: View {
    let window: MainWindowModel
    let polls: MessagePolls
    /// Whether one of the polls still takes answers.
    let isOpen: Bool

    var body: some View {
        if polls.isAnswering {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(.Polls.sending).foregroundStyle(.secondary)
            }
        } else if polls.isLoading {
            ProgressView().controlSize(.small)
        } else if polls.answerProblem == .unconfirmed {
            notice("exclamationmark.triangle", .Polls.unconfirmed) { reloadButton }
        } else if case .notSent(let problem) = polls.answerProblem {
            notice("exclamationmark.triangle", text(for: problem)) {
                if problem == .sessionExpired { signInButton }
            }
        } else if isOpen, !polls.canAnswer {
            if window.services.account.state != .signedIn {
                notice("person.crop.circle.badge.exclamationmark", .Polls.needsSignIn) { signInButton }
            } else if !polls.isOnline {
                notice("wifi.slash", .Polls.needsConnection) {}
            } else if polls.problem != nil {
                notice("exclamationmark.triangle", .Polls.needsReload) { reloadButton }
            }
        }
    }

    private var reloadButton: some View {
        Button(.Polls.reload) { polls.load() }
            .disabled(!polls.isOnline)
    }

    private var signInButton: some View { Button(.Reader.signIn) { window.isSigningIn = true } }

    private func text(for problem: SyncProblem) -> LocalizedStringResource {
        switch problem {
        case .noConnection: .Polls.notSentOffline
        case .sessionExpired: .Polls.notSentExpired
        case .server(let message): .Polls.notSentServer(message: message)
        case .unexpectedAnswer, .storage: .Polls.notSent
        }
    }

    private func notice(
        _ systemImage: String, _ text: LocalizedStringResource, @ViewBuilder action: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label { Text(plain: text) } icon: { Image(systemName: systemImage) }
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            action()
        }
    }
}
