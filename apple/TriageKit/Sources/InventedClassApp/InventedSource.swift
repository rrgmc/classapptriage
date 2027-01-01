import ClassAppTriage
import Foundation

/// What `Resources/demo/content.json` holds. The demo of the Android app reads the same file.
struct InventedSource: Decodable, Sendable {
    struct User: Decodable, Sendable {
        var id: Int
        var name: String
        var email: String
    }

    struct Inbox: Decodable, Sendable {
        var id: Int
        var name: String
        var school: String
        /// The language of its messages, such as "pt".
        var language: String
    }

    struct Message: Decodable, Sendable {
        var id: Int
        var inbox: Int
        var sender: Int
        var hoursAgo: Double
        var label: Int?
        var unread: Bool?
        var summary: String
        var subject: String?
        var groups: [String]?
        var recipients: Int?
        /// Set for a message that the inbox itself sent.
        var recipient: Int?
        var body: String
        var files: [InventedContent.File]?
        var reports: [InventedContent.Report]?
        var polls: [Poll]?
        var forms: Int?
        var events: Int?
        var charges: Int?
    }

    struct Poll: Decodable, Sendable {
        var id: Int
        var question: String
        var options: [InventedContent.Option]
        var maxChoices: Int?
        /// Below zero for a deadline that is still to come.
        var deadlineHoursAgo: Double?
        var expired: Bool?
        var deleted: Bool?
        var chosen: [Int]?
    }

    struct Moment: Decodable, Sendable {
        var id: Int
        var inbox: Int
        var author: Int
        var hoursAgo: Double
        var caption: String
        var files: [String]
        var liked: Bool?
        var likes: Int?
    }

    /// A message that arrives while the demo runs.
    struct News: Decodable, Sendable {
        var inbox: Int
        var sender: Int
        var summary: String
        var body: String
    }

    var user: User
    var inboxes: [Inbox]
    /// The rules of the demo, which also know the words of the school in English.
    var rules: TriageConfig
    /// The width and height of the files of the moments.
    var pictureSizes: [String: [Int]]
    var labels: [InventedContent.Label]
    var people: [InventedContent.Person]
    var messages: [Message]
    var moments: [Moment]
    var news: [News]

    static let shared: InventedSource = {
        do {
            return try JSONDecoder().decode(
                InventedSource.self, from: Data(contentsOf: InventedFiles.folder.appending(path: "content.json")))
        } catch {
            fatalError("content.json of the demo cannot be read: \(error)")
        }
    }()

    func person(_ id: Int) -> InventedContent.Person {
        people.first { $0.id == id } ?? InventedContent.Person(id: id, name: "")
    }
}

extension InventedContent {
    static var office: Person { InventedSource.shared.person(InventedSource.shared.news[0].sender) }

    /// The messages of a school in Portuguese and of one in English.
    public init(now: Date = .now) {
        let source = InventedSource.shared
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

        labels = source.labels
        messages = source.messages.map { item in
            var message = Message(
                id: item.id, inboxID: item.inbox, sender: source.person(item.sender), sent: ago(item.hoursAgo),
                summary: item.summary, body: item.body)
            message.subject = item.subject
            message.label = item.label.flatMap { id in source.labels.first { $0.id == id } }
            message.isUnread = item.unread ?? false
            message.groups = item.groups ?? []
            message.recipients = item.recipients ?? 1
            message.recipient = item.recipient.map(source.person)
            message.files = item.files ?? []
            message.reports = item.reports ?? []
            message.polls = (item.polls ?? []).map { poll in
                Poll(
                    id: poll.id, question: poll.question, options: poll.options, maxChoices: poll.maxChoices ?? 1,
                    deadline: poll.deadlineHoursAgo.map(ago), isExpired: poll.expired ?? false,
                    isDeleted: poll.deleted ?? false, chosen: poll.chosen ?? [])
            }
            message.forms = item.forms ?? 0
            message.events = item.events ?? 0
            message.charges = item.charges ?? 0
            return message
        }
        .sorted { $0.sent > $1.sent }
        moments = source.moments.map { item in
            Moment(
                id: item.id, inboxID: item.inbox, author: source.person(item.author), created: ago(item.hoursAgo),
                caption: item.caption, files: item.files, isLiked: item.liked ?? false, likes: item.likes ?? 0)
        }
    }
}
