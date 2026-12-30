#if DEBUG
    import Foundation

    /// What is on the invented server. Every name in it is made up.
    public struct InventedContent: Sendable {
        public struct Label: Sendable {
            public var id: Int
            public var title: String
            public var color: String

            var json: [String: Any] { ["id": id, "title": title, "color": color] }
        }

        public struct Person: Sendable {
            public var id: Int
            public var name: String
            /// The name of a file of ``InventedFiles``.
            public var picture: String?

            var json: [String: Any] { ["id": id, "fullname": name, "disabled": false] }

            func json(files: String) -> [String: Any] {
                var json = json
                if let picture { json["picture"] = ["id": id, "uri": files + picture, "key": picture] as [String: Any] }
                return json
            }
        }

        public struct File: Sendable {
            public var id: Int
            /// FILE, IMAGE, VIDEO or AUDIO.
            public var type: String
            /// The name of a file of ``InventedFiles``.
            public var file: String
            public var name: String
            public var size: Int
        }

        public struct Report: Sendable {
            public var id: Int
            public var name: String
            public var rows: [(name: String, values: [String])]
        }

        public struct Poll: Sendable {
            public var id: Int
            public var question: String
            public var options: [(id: Int, text: String)]
            public var maxChoices = 1
            public var deadline: Date?
            public var isExpired = false
            public var isDeleted = false
            public var chosen: [Int] = []

            func json(inboxID: Int) -> [String: Any] {
                [
                    "id": id, "name": question, "expired": isExpired, "deleted": isDeleted ? true : NSNull(),
                    "dateLimit": deadline.map { $0.formatted(.iso8601) } ?? NSNull(), "optionNumber": maxChoices,
                    "summary": ["nodes": options.map { ["id": $0.id, "value": $0.text] as [String: Any] }],
                    "results": ["nodes": chosen.map { ["entityId": inboxID, "surveyOptionId": $0] }],
                ]
            }
        }

        public struct Message: Sendable {
            public var id: Int
            public var inboxID: Int
            public var sender: Person
            public var sent: Date
            public var summary: String
            public var subject: String?
            public var body: String
            public var label: Label?
            public var isUnread = false
            public var isDeleted = false
            public var groups: [String] = []
            public var recipients = 1
            public var files: [File] = []
            public var reports: [Report] = []
            public var polls: [Poll] = []
            public var forms = 0
            public var events = 0
            public var charges = 0
            /// Set for a message that the inbox itself sent.
            public var recipient: Person?

            public init(
                id: Int, inboxID: Int, sender: Person, sent: Date, summary: String, body: String = "<p>Invented.</p>"
            ) {
                self.id = id
                self.inboxID = inboxID
                self.sender = sender
                self.sent = sent
                self.summary = summary
                self.body = body
            }

            private var commonJSON: [String: Any] {
                [
                    "id": id, "summary": summary, "statusText": "READ", "created": sent.formatted(.iso8601),
                    "sentAt": sent.formatted(.iso8601), "pin": false, "public": false, "recipientsCount": recipients,
                    "user": ["id": sender.id + 1, "fullname": sender.name],
                    "toEntity": recipient?.json ?? NSNull(), "label": label?.json ?? NSNull(),
                ]
            }

            func listJSON(files address: String) -> [String: Any] {
                func count(_ type: String) -> Int { files.count { $0.type == type } }
                return commonJSON.merging([
                    // As on the real server, this says nothing about the person who is signed in.
                    "status": 2, "unread": 0, "type": "MESSAGE",
                    "entity": sender.json(files: address),
                    "imagesCount": count("IMAGE"), "videosCount": count("VIDEO"), "audiosCount": count("AUDIO"),
                    "filesCount": count("FILE"), "surveysCount": polls.count, "reportsCount": reports.count,
                    "formsCount": forms, "commitmentsCount": events, "chargesCount": charges,
                ]) { $1 }
            }

            func detailJSON(files address: String) -> [String: Any] {
                let body = body.replacing("{files}", with: address)
                return commonJSON.merging([
                    "subject": subject ?? NSNull(), "content": body.isEmpty ? NSNull() : body,
                    "rendered": body.isEmpty ? NSNull() : body, "entity": sender.json(files: address),
                    "tags": ["nodes": groups.enumerated().map { ["id": $0 + 1, "name": $1] as [String: Any] }],
                    "medias": [
                        "nodes": files.map { file -> [String: Any] in
                            [
                                "id": file.id, "type": file.type, "uri": address + file.file,
                                "original": address + file.file, "filename": file.name, "key": file.file,
                                "size": file.size,
                            ]
                        }
                    ],
                    "reports": [
                        "nodes": reports.map { report -> [String: Any] in
                            [
                                "id": report.id, "name": report.name,
                                "results": [
                                    "nodes": report.rows.enumerated().map { index, row -> [String: Any] in
                                        [
                                            "reportFieldId": index + 1, "entityId": NSNull(), "name": row.name,
                                            "type": row.values.count > 1 ? "CHECK" : "TEXT", "value": row.values,
                                        ]
                                    }
                                ],
                            ]
                        }
                    ],
                ]) { $1 }
            }
        }

        public struct Moment: Sendable {
            public var id: Int
            public var inboxID: Int
            public var author: Person
            public var created: Date
            public var caption: String
            /// Names of files of ``InventedFiles``.
            public var files: [String]
            public var isLiked = false
            public var likes = 0

            func json(files address: String) -> [String: Any] {
                [
                    "id": id, "created": created.formatted(.iso8601), "content": caption, "type": "MOMENT",
                    "entity": author.json(files: address),
                    "reaction": isLiked ? ["type": "LIKE"] : NSNull(), "reactions": ["totalCount": likes],
                    "medias": [
                        "nodes": files.enumerated().map { index, file -> [String: Any] in
                            let isVideo = file.hasSuffix(".mp4")
                            return [
                                "id": id * 10 + index, "mimetype": isVideo ? "video/mp4" : "image/jpeg",
                                // As on the real server, the plain address of a photo is a small version of it.
                                "uri": address + (isVideo ? file : "small-" + file), "original": address + file,
                                "thumbnail": isVideo ? address + "small-photo-park.jpg" : NSNull(), "origName": file,
                                "width": isVideo ? 640 : file.hasPrefix("photo-library") ? 860 : 1280,
                                "height": isVideo ? 360 : file.hasPrefix("photo-library") ? 1280 : 860,
                            ]
                        }
                    ],
                ]
            }
        }

        static let userID = 9001
        /// The ids of the two inboxes.
        public static let inboxIDs = [101, 102]

        /// Newest first.
        public var messages: [Message]
        public var moments: [Moment]
        var labels: [Label]
        /// Where the files are, with a slash at the end.
        var filesAddress = ""

        var viewerJSON: [String: Any] {
            func inbox(_ id: Int, _ name: String, _ school: String) -> [String: Any] {
                [
                    "id": id, "fullname": name, "type": "STUDENT", "disabled": false,
                    "organization": ["id": id + 100, "fullname": school],
                ]
            }
            return [
                "id": Self.userID, "fullname": "Ana Exemplo", "email": "ana@example.com", "language": "pt",
                "entities": [
                    "nodes": [
                        inbox(Self.inboxIDs[0], "Bia Exemplo", "Escola Inventada"),
                        inbox(Self.inboxIDs[1], "Ben Example", "Invented School"),
                    ]
                ],
            ]
        }

        // MARK: - Reading and changing

        func listed(inboxID: Int, folder: String) -> [Message] {
            messages.filter { message in
                guard message.inboxID == inboxID else { return false }
                switch folder {
                case "": return !message.isDeleted
                case "UNREAD_BY_NTF": return !message.isDeleted && message.isUnread
                case "READ": return !message.isDeleted && !message.isUnread
                case "SENT": return !message.isDeleted && message.sender.id == inboxID
                case "RECEIVED": return !message.isDeleted && message.sender.id != inboxID
                case "DELETED": return message.isDeleted
                default: return false
                }
            }
        }

        public func message(_ id: Int, inboxID: Int) -> Message? {
            messages.first { $0.id == id && $0.inboxID == inboxID }
        }

        private mutating func change(_ id: Int, inboxID: Int, _ change: (inout Message) -> Void) {
            guard let index = messages.firstIndex(where: { $0.id == id && $0.inboxID == inboxID }) else { return }
            change(&messages[index])
        }

        public mutating func setUnread(_ unread: Bool, id: Int, inboxID: Int) {
            change(id, inboxID: inboxID) { $0.isUnread = unread }
        }

        public mutating func delete(id: Int, inboxID: Int) {
            change(id, inboxID: inboxID) { $0.isDeleted = true }
        }

        /// Adds an unread message that arrives now.
        public mutating func addNewMessage(summary: String, inboxID: Int = inboxIDs[0]) {
            let id = (messages.map(\.id).max() ?? 0) + 1
            var message = Message(
                id: id, inboxID: inboxID, sender: Self.office, sent: .now, summary: summary,
                body: "<p>\(summary)</p>")
            message.isUnread = true
            messages.insert(message, at: 0)
        }
    }
#endif
