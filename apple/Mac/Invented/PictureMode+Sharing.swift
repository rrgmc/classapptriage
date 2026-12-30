#if DEBUG
    import AppKit
    import ClassApp
    import InventedClassApp
    import TriageKit

    /// The arguments of `--picture` for moments, polls and sharing.
    extension PictureMode {
        /// Opens a moment and answers a poll, as the arguments say. `--message` already opened its message.
        static func prepareMomentsAndPolls(_ app: AppModel) async {
            let feed = app.window.momentsFeed
            feed?.refresh()
            await feed?.waitUntilDone()
            let moment = InventedMode.value(of: "--moment").flatMap { Int($0) }
            if let moment { app.window.moments.selection = moment }
            let polls = app.window.reader.key.map(app.services.polls.polls)
            polls?.load()
            await polls?.waitUntilDone()

            if InventedMode.has("--then-offline") {
                InventedMode.server.behavior.isOffline = true
                app.services.sync.sync()
                await app.services.sync.waitUntilDone()
            }
            func operations(_ argument: String) -> Set<String> {
                Set((InventedMode.value(of: argument) ?? "").split(separator: ",").map(String.init))
            }
            InventedMode.server.behavior.lostAnswers = operations("--lost")
            InventedMode.server.behavior.unreachableOperations = operations("--unreachable")

            if let moment, InventedMode.has("--like") { feed?.toggleLike(moment) }
            if InventedMode.has("--play"), let file = app.window.targetMomentFile { app.window.moments.play(file.file) }
            if let polls, let option = InventedMode.value(of: "--answer").flatMap({ Int($0) }),
                let poll = polls.polls?.first(where: { $0.options.contains { $0.id == option } })
            {
                polls.answer(poll.id, with: option)
                await polls.waitUntilDone()
            }
        }

        /// What the open message looks like when it is shared: `--export=pdf`, `--export=text`, or
        /// `--export=picture` with `--page=2` for a later one. Nil without the argument.
        static func export(_ app: AppModel) async throws -> Data? {
            guard let form = InventedMode.value(of: "--export"), let message = app.window.sharedMessage else { return nil }
            let sharing = app.window.sharing
            switch form {
            case "text": return Data((try await sharing.prepareText(of: message).text ?? "").utf8)
            case "pdf": return MessagePages(try await sharing.document(of: message), format: .pdf).pdf()
            default:
                let pictures = MessagePages(try await sharing.document(of: message), format: .picture).pictures()
                let page = InventedMode.value(of: "--page").flatMap { Int($0) } ?? 1
                return pictures.indices.contains(page - 1) ? pictures[page - 1] : nil
            }
        }

        /// Clicks the points of the main window that `--click=475,273/524,326` names, in points from the top
        /// left, one after the other. The events go to this app only.
        static func click(in window: NSWindow) async {
            for point in (InventedMode.value(of: "--click") ?? "").split(separator: "/") {
                let position = point.split(separator: ",").compactMap { Double($0) }
                guard position.count == 2 else { continue }
                let events = [NSEvent.EventType.leftMouseDown, .leftMouseUp].compactMap {
                    NSEvent.mouseEvent(
                        with: $0, location: NSPoint(x: position[0], y: window.frame.height - position[1]),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
                }
                for event in events { window.postEvent(event, atStart: false) }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
#endif
