import ClassApp
import LinkPresentation
import SwiftUI
import TriageKit
import UIKit

extension ShareForm {
    fileprivate var systemImage: String {
        switch self {
        case .text: "text.alignleft"
        case .picture: "photo"
        case .pdf: "doc.text"
        case .attachments: "paperclip"
        }
    }
}

/// The button that shares, in the toolbar of a message and of a moment.
struct ShareMenu<Items: View>: View {
    let sharing: SharingModel
    /// Whether there is something to share yet.
    let isReady: Bool
    @ViewBuilder let items: Items

    var body: some View {
        if sharing.isWorking {
            ProgressView()
        } else {
            Menu(.Sharing.share, systemImage: "square.and.arrow.up") { items }.disabled(!isReady)
        }
    }
}

/// Shares the open message. Without its content, there is nothing to share.
struct ShareMessageButton: View {
    let screen: MainScreenModel
    let message: ListedMessage
    private var sharing: SharingModel { screen.sharing }

    var body: some View {
        ShareMenu(sharing: sharing, isReady: screen.shows(message.key)) {
            ForEach(ShareForm.allCases, id: \.self) { form in
                Button(form.title(for: message), systemImage: form.systemImage) { sharing.share(message, as: form) }
                    .disabled(form == .attachments && message.attachmentCount == 0)
            }
            Divider()
            Button(.Sharing.copyText, systemImage: "doc.on.doc") { sharing.copyText(of: message) }
        }
    }
}

extension MainScreenModel {
    /// Whether a tab shows the content of this message.
    func shows(_ key: MessageKey) -> Bool {
        readings.values.contains { $0.key == key && $0.reader.detail != nil }
    }
}

/// The items that share the photos and videos of a moment.
struct MomentSharingItems: View {
    let sharing: SharingModel
    let moment: Moment
    let inboxID: Int

    var body: some View {
        let files = moment.files(inboxID: inboxID)
        if files.count > 1 {
            Button(.Sharing.allFiles(count: files.count), systemImage: "square.and.arrow.up") {
                sharing.share(files.map(\.file), of: moment)
            }
        } else if let file = files.first {
            Button(file.isVideo ? .Sharing.thisVideo : .Sharing.thisPhoto, systemImage: "square.and.arrow.up") {
                sharing.share([file.file], of: moment)
            }
        }
    }
}

/// The share sheet, the question about missing images, and what went wrong.
struct SharingSheets: ViewModifier {
    @Bindable var sharing: SharingModel

    func body(content: Content) -> some View {
        content
            .background { SharePresenter(shared: $sharing.shared) }
            .alert(
                Text(.Sharing.imagesMissingTitle),
                isPresented: Binding { sharing.isAskingWithoutImages } set: { if !$0 { sharing.goOnWithoutImages(false) } }
            ) {
                Button(.Sharing.goOnWithout) { sharing.goOnWithoutImages(true) }
                Button(.Account.cancel, role: .cancel) { sharing.goOnWithoutImages(false) }
            } message: {
                Text(.Sharing.imagesMissingMessage)
            }
            .alert(
                Text(verbatim: sharing.failure?.title ?? ""),
                isPresented: Binding { sharing.failure != nil } set: { if !$0 { sharing.failure = nil } },
                presenting: sharing.failure
            ) { _ in
            } message: { failure in
                Text(verbatim: failure.message)
            }
    }
}

/// Opens the share sheet of the system. A sheet of SwiftUI would put it into another sheet.
private struct SharePresenter: UIViewControllerRepresentable {
    @Binding var shared: Shareable?

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let shared else {
            if controller.presentedViewController is UIActivityViewController { controller.dismiss(animated: true) }
            return
        }
        guard controller.presentedViewController == nil else { return }
        let sheet = UIActivityViewController(activityItems: SharedItem.items(of: shared), applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in self.shared = nil }
        // On an iPad it is a popover, which needs a place. The button is in a menu that is closed by now.
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        controller.present(sheet, animated: true)
    }
}

/// A text or a file in the share sheet, with the title of the message as the subject of an email. The system asks for
/// it on other threads than the main one.
nonisolated final class SharedItem: NSObject, UIActivityItemSource {
    let title: String
    let item: Any

    private init(title: String, item: Any) {
        self.title = title
        self.item = item
    }

    @MainActor static func items(of shareable: Shareable) -> [SharedItem] {
        shareable.items.map { SharedItem(title: shareable.title, item: $0) }
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { item }

    func activityViewController(
        _ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?
    ) -> Any? { item }

    func activityViewController(
        _ controller: UIActivityViewController, subjectForActivityType type: UIActivity.ActivityType?
    ) -> String { title }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        if let file = item as? URL {
            metadata.originalURL = file
            metadata.imageProvider = NSItemProvider(contentsOf: file)
        }
        return metadata
    }
}
