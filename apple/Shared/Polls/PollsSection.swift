import ClassApp
import SwiftUI
import TriageKit

/// The polls of the open message. An answer is final, so the app asks before it sends one.
struct PollsSection: View {
    let services: TriageServices
    let message: ListedMessage
    /// Whether the message has a page on the web.
    let opensWeb: Bool
    /// Asks for the password again.
    let signIn: () -> Void

    var body: some View {
        if message.message.surveysCount > 0 {
            PollsView(services: services, polls: services.polls.polls(of: message.key), opensWeb: opensWeb, signIn: signIn)
        }
    }
}

private struct PollsView: View {
    let services: TriageServices
    let polls: MessagePolls
    let opensWeb: Bool
    let signIn: () -> Void

    /// The polls are loaded again when one of these changes.
    private struct Occasion: Equatable {
        var isOnline: Bool
        var isSignedIn: Bool
    }

    private var isSignedIn: Bool { services.account.state == .signedIn }

    var body: some View {
        Group {
            if let known = polls.polls, !known.isEmpty {
                ForEach(known) { PollCard(poll: $0, polls: polls) }
                PollsStatus(
                    services: services, polls: polls, isOpen: known.contains { $0.remaining > 0 }, signIn: signIn)
            } else if polls.polls != nil {
                // The list of messages promised a poll.
                #if os(macOS)
                    MissingPartNotice(part: .known(.poll), key: polls.key, opensWeb: opensWeb)
                #else
                    MissingPartsNotice(parts: [.known(.poll)], key: polls.key, opensWeb: opensWeb)
                #endif
            } else if polls.isLoading || polls.problem == nil {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            } else {
                MissingPolls(services: services, polls: polls, opensWeb: opensWeb, signIn: signIn)
            }
        }
        .task(id: Occasion(isOnline: polls.isOnline, isSignedIn: isSignedIn)) { polls.load() }
    }
}

/// Stands in for polls that are not on this device.
private struct MissingPolls: View {
    let services: TriageServices
    let polls: MessagePolls
    let opensWeb: Bool
    let signIn: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(polls.isOnline ? .Polls.loadFailed : .Polls.loadOffline, systemImage: MessageIcon.poll.systemImage)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            buttons
        }
    }

    #if os(macOS)
        private var buttons: some View {
            HStack {
                loadButton
                Button(.Reader.openInWeb) { openURL(polls.key.webURL) }
                    .disabled(!opensWeb)
            }
        }
    #else
        private var buttons: some View {
            VStack(alignment: .leading, spacing: 8) {
                loadButton
                if opensWeb { OpenInWebButton(key: polls.key) }
            }
        }
    #endif

    @ViewBuilder private var loadButton: some View {
        if services.account.state != .signedIn {
            Button(.Reader.signIn, action: signIn)
        } else {
            Button(.Polls.reload) { polls.load() }
        }
    }
}

/// A poll with its options, the own answer and the deadline.
private struct PollCard: View {
    let poll: Poll
    let polls: MessagePolls
    @State private var selected: Int?
    @State private var isAsking = false

    #if os(macOS)
        private static let insets = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
    #else
        // The box already has the margins of the system.
        private static let insets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0)
    #endif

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
            .padding(Self.insets)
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
        choices(poll.options.filter { !poll.chosen.contains($0.id) })
            .disabled(!polls.canAnswer)
        Button(.Polls.sendAndAsk) { isAsking = true }
            .disabled(selectedOption.map { !polls.canAnswer(poll, with: $0.id) } ?? true)
    }

    #if os(macOS)
        private func choices(_ options: [PollOption]) -> some View {
            Picker(selection: $selected) {
                ForEach(options) { Text(verbatim: $0.value).tag($0.id as Int?) }
            } label: {
                Text(verbatim: poll.name)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
    #else
        /// An iPhone has no radio buttons, so each option is a row with a circle.
        private func choices(_ options: [PollOption]) -> some View {
            ForEach(options) { option in
                let isSelected = selected == option.id
                Button { selected = option.id } label: {
                    Label { Text(verbatim: option.value).multilineTextAlignment(.leading) } icon: {
                        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                    // A row is high enough for a finger.
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    #endif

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
    let services: TriageServices
    let polls: MessagePolls
    /// Whether one of the polls still takes answers.
    let isOpen: Bool
    let signIn: () -> Void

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
            if services.account.state != .signedIn {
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

    private var signInButton: some View { Button(.Reader.signIn, action: signIn) }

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
