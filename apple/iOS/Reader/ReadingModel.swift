import Observation
import SwiftUI
import TriageKit

/// What a tab has open: a message, and a file of it.
///
/// Every tab that lists messages has a model of its own, and keeps its message while another tab is in front.
@Observable
final class ReadingModel {
    let reader: MessageReader
    let preview: FilePreview

    init(services: TriageServices) {
        reader = services.makeReader()
        preview = FilePreview(files: services.files)
    }

    /// The open message. Nil closes it.
    var key: MessageKey? {
        get { reader.key }
        set {
            guard newValue != key else { return }
            preview.close()
            reader.open(newValue)
        }
    }

    /// The messages that are selected for a command. Nil while a tap opens a message instead.
    var selected: Set<MessageKey>?
    var isSelecting: Bool { selected != nil }
    /// The title of the list during the selection.
    var title: LocalizedStringResource? { selected.map { $0.isEmpty ? .Actions.selectMessages : .Actions.selected(count: $0.count) } }

    /// What a narrow window shows: the list or the message. Going back to the list closes the message.
    var column: NavigationSplitViewColumn {
        get { key == nil ? .sidebar : .detail }
        set { if newValue == .sidebar { key = nil } }
    }
}
