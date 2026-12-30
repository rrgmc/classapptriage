#if DEBUG
    import Foundation

    /// The GraphQL side of the server: see docs/API.md of `classapp-lib`.
    extension InventedServer {
        private struct Rejection: Error {
            var status = 400
            var message: String
        }

        func answer(_ body: Data, isAuthorized: Bool) -> (status: Int, body: Data) {
            guard let request = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                let operation = request["operationName"] as? String
            else { return (400, Data()) }
            // JSON objects cannot leave the lock, but their data can.
            let variables = (try? JSONSerialization.data(withJSONObject: request["variables"] ?? [:])) ?? Data()
            return state.withLock { state in
                state.operations.append(operation)
                let variables = (try? JSONSerialization.jsonObject(with: variables)) as? [String: Any] ?? [:]
                if ["updateRecipientInBatch", "createMessageStatusInBatch"].contains(operation),
                    state.behavior.hasFaultyChanges
                {
                    return (503, Data("<html>Service unavailable</html>".utf8))
                }
                do {
                    let data = try Self.run(operation, Arguments(variables), isAuthorized: isAuthorized, state: &state)
                    return (200, Self.json(["data": data]))
                } catch let rejection as Rejection {
                    let error = ["message": rejection.message, "name": "GraphQLError"]
                    return (rejection.status, Self.json(["errors": [error]]))
                } catch {
                    return (400, Self.json(["errors": [["message": "Invalid answer", "name": "GraphQLError"]]]))
                }
            }
        }

        static func operationName(of body: Data) -> String {
            let request = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
            return request?["operationName"] as? String ?? ""
        }

        private static func json(_ value: [String: Any]) -> Data {
            (try? JSONSerialization.data(withJSONObject: value)) ?? Data()
        }

        /// The variables of a request, or its `input`.
        private struct Arguments {
            var values: [String: Any]

            init(_ values: [String: Any]) { self.values = values["input"] as? [String: Any] ?? values }

            func text(_ name: String) -> String { values[name] as? String ?? "" }
            func int(_ name: String) -> Int { values[name] as? Int ?? 0 }
            func ints(_ name: String) -> [Int] { values[name] as? [Int] ?? [] }
        }

        private static func run(
            _ operation: String, _ arguments: Arguments, isAuthorized: Bool, state: inout State
        ) throws -> [String: Any] {
            switch operation {
            case "GetAuthenticationMethod":
                return ["getAuthenticationMethod": ["authenticationMethod": "password", "isNewUser": false]]
            case "passwordAuthenticate":
                if arguments.text("password") == "wrong" { throw Rejection(message: "Senha incorreta") }
                let login = arguments.text("email") + arguments.text("phone")
                state.behavior.isSessionExpired = false
                return ["passwordAuthenticate": ["requiresOtp": login.hasPrefix("code"), "user": user(login)]]
            case "sendCode":
                return ["sendCode": ["__typename": "SendCodePayload"]]
            case "codeAuthenticate":
                if arguments.text("code") == "wrong" { throw Rejection(message: "Código inválido") }
                state.behavior.isSessionExpired = false
                return ["codeAuthenticate": ["user": user(arguments.text("address"))]]
            default:
                break
            }

            if !isAuthorized || state.behavior.isSessionExpired {
                throw Rejection(status: 401, message: "Not authorized")
            }
            if ["updateRecipientInBatch", "createMessageStatusInBatch", "createSurveyResult", "createReaction",
                "deleteReaction",
            ].contains(operation), state.behavior.rejectsChanges {
                throw Rejection(message: "Rejeitado pelo servidor inventado")
            }

            let inboxID = arguments.int("entityId")
            switch operation {
            case "ViewerQuery":
                return ["viewer": state.content.viewerJSON]
            case "EntityLabelsQuery":
                return ["node": ["organization": ["labels": ["nodes": state.content.labels.map(\.json)]]]]
            case "EntityMessagesQuery":
                let search = arguments.text("search").lowercased()
                let labels = Set(arguments.ints("labelIds"))
                let messages = state.content.listed(inboxID: inboxID, folder: arguments.text("folder")).filter {
                    (labels.isEmpty || labels.contains($0.label?.id ?? 0))
                        && (search.isEmpty || "\($0.summary) \($0.body)".lowercased().contains(search))
                }
                let files = state.content.filesAddress
                return ["node": ["messages": page(messages.map { $0.listJSON(files: files) }, arguments)]]
            case "EntityMessageQuery":
                guard let message = state.content.message(arguments.int("id"), inboxID: inboxID) else {
                    return ["node": ["message": NSNull()]]
                }
                state.openedMessages.append(message.id)
                return ["node": ["message": message.detailJSON(files: state.content.filesAddress)]]
            case "MessageQuery":
                return ["node": NSNull()]
            case "MessageSurveyResultsEntityQuery":
                let polls = state.content.message(arguments.int("messageId"), inboxID: inboxID)?.polls ?? []
                return ["node": ["message": ["surveys": ["nodes": polls.map { $0.json(inboxID: inboxID) }]]]]
            case "createSurveyResult":
                try state.content.vote(poll: arguments.int("surveyId"), option: arguments.int("surveyOptionId"))
                return ["createSurveyResult": [:] as [String: Any]]
            case "updateRecipientInBatch":
                try accept(arguments, state: &state)
                for id in arguments.ints("messagesId") {
                    state.content.setUnread(arguments.text("status") == "AS_UNREAD", id: id, inboxID: inboxID)
                }
                return ["updateRecipientInBatch": [:] as [String: Any]]
            case "createMessageStatusInBatch":
                try accept(arguments, state: &state)
                for id in arguments.ints("messagesId") { state.content.delete(id: id, inboxID: inboxID) }
                return ["createMessageStatusInBatch": [:] as [String: Any]]
            case "EntityMomentsQuery":
                let files = state.content.filesAddress
                let search = arguments.text("search").lowercased()
                let moments = state.content.moments.filter {
                    $0.inboxID == inboxID && (search.isEmpty || $0.caption.lowercased().contains(search))
                }
                return ["node": ["moments": page(moments.map { $0.json(files: files) }, arguments)]]
            case "createReaction", "deleteReaction":
                state.content.like(operation == "createReaction", moment: arguments.int("messageId"))
                return [operation: [:] as [String: Any]]
            default:
                throw Rejection(message: "Invalid request")
            }
        }

        /// Records a request that changes messages, or rejects it.
        private static func accept(_ arguments: Arguments, state: inout State) throws {
            let change = ReceivedChange(
                inboxID: arguments.int("entityId"), messageIDs: arguments.ints("messagesId"),
                status: arguments.text("status"))
            if !state.behavior.rejectedMessages.isDisjoint(with: change.messageIDs) {
                throw Rejection(message: "Mensagem rejeitada pelo servidor inventado")
            }
            state.receivedChanges.append(change)
            if let left = state.behavior.changesUntilOffline {
                state.behavior.changesUntilOffline = left > 1 ? left - 1 : nil
                if left <= 1 { state.behavior.isOffline = true }
            }
        }

        private static func user(_ login: String) -> [String: Any] {
            [
                "id": login.hasPrefix("other") ? InventedContent.userID + 1 : InventedContent.userID,
                "oauthProvider": ["accessToken": "invented-token", "refreshToken": "invented-refresh-token"],
            ]
        }

        private static func page(_ nodes: [[String: Any]], _ arguments: Arguments) -> [String: Any] {
            let offset = arguments.int("offset")
            let limit = max(arguments.int("limit"), 1)
            return [
                "nodes": Array(nodes.dropFirst(offset).prefix(limit)),
                "pageInfo": ["hasPreviousPage": offset > 0, "hasNextPage": nodes.count > offset + limit],
            ]
        }
    }

    extension InventedContent {
        struct VoteRejected: Error {}

        fileprivate mutating func vote(poll pollID: Int, option: Int) throws {
            for index in messages.indices {
                guard let poll = messages[index].polls.firstIndex(where: { $0.id == pollID }) else { continue }
                let value = messages[index].polls[poll]
                guard !value.isExpired, !value.isDeleted, value.chosen.count < value.maxChoices, !value.chosen.contains(option),
                    value.options.contains(where: { $0.id == option })
                else { throw VoteRejected() }
                messages[index].polls[poll].chosen.append(option)
                return
            }
            throw VoteRejected()
        }

        fileprivate mutating func like(_ liked: Bool, moment id: Int) {
            guard let index = moments.firstIndex(where: { $0.id == id }), moments[index].isLiked != liked else { return }
            moments[index].isLiked = liked
            moments[index].likes += liked ? 1 : -1
        }
    }
#endif
