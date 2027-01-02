import ClassApp
import SwiftUI
import TriageKit

enum MomentsFeature {
    /// Whether the sidebar and the Mailbox menu offer the moments.
    static let isAvailable = true
}

extension MainWindowModel {
    /// The moments of the selected mailbox, or nil when it holds messages.
    var momentsFeed: MomentsFeed? {
        guard let mailbox, mailbox.kind == .moments else { return nil }
        return services.moments.feed(inboxID: mailbox.inboxID)
    }

    /// The moment in the reading pane.
    var openMoment: Moment? { moments.selection.flatMap { momentsFeed?.moment($0) } }

    /// The photos and videos of the moment in the reading pane.
    var openMomentFiles: [MomentFile] {
        guard let inboxID = mailbox?.inboxID else { return [] }
        return openMoment?.files(inboxID: inboxID) ?? []
    }

    /// The photo or video that commands act on: the selected one, or the first one.
    var targetMomentFile: MomentFile? {
        let files = openMomentFiles
        return files.first { $0.file == preview.selected } ?? files.first
    }
}

/// The items for the open moment, in the Message menu.
struct MomentsMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        let moment = window?.openMoment
        Button(moment?.liked == true ? .Moments.unlike : .Moments.like) {
            if let moment { window?.momentsFeed?.toggleLike(moment.id) }
        }
        .keyboardShortcut("l")
        .disabled(moment.map { window?.momentsFeed?.liking.contains($0.id) == true } ?? true)
        let file = window?.targetMomentFile
        Button(.Moments.playVideo) { if let file { window?.moments.play(file.file) } }
            .disabled(file?.isVideo != true)
        Divider()
    }
}
