import ClassApp
import SwiftUI
import TriageKit

extension MainScreenModel {
    /// The moments of the inbox.
    var momentsFeed: MomentsFeed? { inboxID.map(services.moments.feed) }

    /// The moment that is open.
    var openMoment: Moment? { moments.selection.flatMap { momentsFeed?.moment($0) } }
}

extension MomentsModel {
    /// What a narrow window shows: the feed or the moment. Going back to the feed closes the moment.
    var column: NavigationSplitViewColumn {
        get { selection == nil ? .sidebar : .detail }
        set { if newValue == .sidebar { selection = nil } }
    }
}

/// The heart of a moment. The like shows at once, and goes back when the server does not take it.
struct LikeButton: View {
    let moment: Moment
    let feed: MomentsFeed

    var body: some View {
        Button { feed.toggleLike(moment.id) } label: {
            Label {
                Text(moment.liked ? .Moments.unlike : .Moments.like)
            } icon: {
                Image(systemName: moment.liked ? "heart.fill" : "heart")
                    .foregroundStyle(moment.liked ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            }
        }
        .disabled(feed.liking.contains(moment.id))
    }
}
