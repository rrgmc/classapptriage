#if DEBUG
    import ClassApp
    import InventedClassApp
    import TriageKit

    /// The arguments for rules, moments, polls and sharing.
    extension InventedStart {
        static func openFeatures(_ app: AppModel) async {
            func operations(_ argument: String) -> Set<String> {
                Set((InventedMode.value(of: argument) ?? "").split(separator: ",").map(String.init))
            }
            let screen = app.screen
            InventedMode.server.behavior.lostAnswers = operations("--lost")
            InventedMode.server.behavior.unreachableOperations = operations("--unreachable")

            if let id = InventedMode.value(of: "--moment").flatMap({ Int($0) }) { await openMoment(id, in: screen) }
            if let moment = screen.openMoment, let feed = screen.momentsFeed {
                if InventedMode.has("--like") { feed.toggleLike(moment.id) }
                if InventedMode.has("--play"), let video = moment.files(inboxID: feed.inboxID).first(where: \.isVideo) {
                    screen.moments.play(video.file)
                }
            }

            guard let message = screen.reading?.key.flatMap(app.services.library.message) else { return }
            let polls = app.services.polls.polls(of: message.key)
            if let option = InventedMode.value(of: "--answer").flatMap({ Int($0) }) {
                polls.load()
                await polls.waitUntilDone()
                if let poll = polls.polls?.first(where: { $0.options.contains { $0.id == option } }) {
                    polls.answer(poll.id, with: option)
                }
            }
            if InventedMode.has("--new-rule") { screen.ruleDraft = RuleDraft(from: [message]) }
            switch InventedMode.value(of: "--share") {
            case "text": screen.sharing.share(message, as: .text)
            case "pdf": screen.sharing.share(message, as: .pdf)
            case "picture": screen.sharing.share(message, as: .picture)
            case "attachments": screen.sharing.share(message, as: .attachments)
            default: break
            }
            if InventedMode.has("--print") { screen.sharing.print(message) }
        }

        private static func openMoment(_ id: Int, in screen: MainScreenModel) async {
            for inbox in screen.services.library.inboxes {
                let feed = screen.services.moments.feed(inboxID: inbox.id)
                feed.refresh()
                await feed.waitUntilDone()
                guard feed.moment(id) != nil else { continue }
                screen.inboxID = inbox.id
                screen.tab = .moments
                screen.moments.selection = id
                return
            }
            print("--moment: there is no moment \(id)")
        }
    }
#endif
