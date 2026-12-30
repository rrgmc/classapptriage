import AppKit
import ClassApp
import SwiftUI
import TriageKit
import UniformTypeIdentifiers

/// A file that is attached to a message.
struct Attachment: Hashable, Identifiable {
    var id: Int
    var file: RemoteFile
    var isImage: Bool
    /// In bytes, or 0 when it is unknown.
    var size: Int

    init?(_ media: Media, owner: FileOwner) {
        guard let url = media.displayURI.flatMap(URL.init(string:)) else { return nil }
        id = media.id
        let name = media.filename.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent
        file = RemoteFile(url: url, name: name, owner: owner)
        isImage = media.type == "IMAGE"
        size = media.size
    }
}

/// The attachments below the text: images as pictures, and the others as files.
struct AttachmentsSection: View {
    let window: MainWindowModel
    let attachments: [Attachment]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(.Reader.attachments)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            let others = attachments.filter { !$0.isImage }
            if !others.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], alignment: .leading, spacing: 10) {
                    ForEach(others) { FileTile(attachment: $0, preview: window.preview) }
                }
            }
            ForEach(attachments.filter(\.isImage)) { AttachedImage(attachment: $0, preview: window.preview) }
        }
        .onChange(of: attachments, initial: true) { window.preview.available = attachments.map(\.file) }
    }
}

private struct AttachedImage: View {
    let attachment: Attachment
    let preview: FilePreview

    var body: some View {
        FilePicture(file: attachment.file) { image, size in
            PreviewableFile(file: attachment.file, preview: preview) {
                image.resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
                    .accessibilityLabel(Text(verbatim: attachment.file.name))
            }
            .frame(maxWidth: size.width, maxHeight: 480, alignment: .leading)
        } placeholder: { state in
            switch state {
            case .loading: PicturePlaceholder(state: state)
            case .failed: FileTile(attachment: attachment, preview: preview).frame(maxWidth: 260)
            }
        }
    }
}

private struct FileTile: View {
    let attachment: Attachment
    let preview: FilePreview

    private var icon: NSImage {
        let ending = (attachment.file.name as NSString).pathExtension
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: ending) ?? .data)
    }

    var body: some View {
        PreviewableFile(file: attachment.file, preview: preview) {
            HStack(spacing: 10) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: attachment.file.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if preview.failed == attachment.file {
                        Text(.Reader.fileFailed)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if attachment.size > 0 {
                        Text(Int64(attachment.size), format: .byteCount(style: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if preview.loading == attachment.file { ProgressView().controlSize(.small) }
            }
            .padding(8)
            .background(.quinary, in: .rect(cornerRadius: 8))
        }
    }
}
