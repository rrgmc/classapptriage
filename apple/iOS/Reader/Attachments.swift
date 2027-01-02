import SwiftUI
import TriageKit
import UniformTypeIdentifiers

/// The attachments below the text: images as pictures, and the others as files.
struct AttachmentsSection: View {
    let preview: FilePreview
    let attachments: [Attachment]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(.Reader.attachments)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            let others = attachments.filter { !$0.isImage }
            if !others.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 10)], alignment: .leading, spacing: 10) {
                    ForEach(others) { FileTile(attachment: $0, preview: preview) }
                }
            }
            ForEach(attachments.filter(\.isImage)) { AttachedImage(attachment: $0, preview: preview) }
        }
        .onChange(of: attachments, initial: true) { preview.available = attachments.map(\.file) }
    }
}

private struct AttachedImage: View {
    let attachment: Attachment
    let preview: FilePreview

    var body: some View {
        FilePicture(file: attachment.file) { image, size in
            Button { preview.open(attachment.file) } label: {
                image.resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: attachment.file.name))
            .accessibilityAddTraits(.isImage)
            .frame(maxWidth: size.width, maxHeight: 480, alignment: .leading)
        } placeholder: { state in
            switch state {
            case .loading: PicturePlaceholder(state: state)
            case .failed: FileTile(attachment: attachment, preview: preview)
            }
        }
    }
}

/// A file with its name and size. A tap opens it.
private struct FileTile: View {
    let attachment: Attachment
    let preview: FilePreview
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters
    @ScaledMetric(relativeTo: .body) private var iconWidth = 28

    /// Whether the file is neither here nor can it be loaded now.
    private var isMissing: Bool {
        preview.failed == attachment.file || (!app.services.sync.isOnline && !preview.isStored(attachment.file))
    }

    var body: some View {
        Button { preview.open(attachment.file) } label: {
            HStack(spacing: 12) {
                // The largest letters need its place.
                if !hasLargestLetters {
                    Image(systemName: attachment.systemImage)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: attachment.file.name)
                    Group {
                        if isMissing {
                            Label(.Reader.fileFailed, systemImage: "wifi.slash")
                        } else if attachment.size > 0 {
                            Text(Int64(attachment.size), format: .byteCount(style: .file))
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if preview.loading == attachment.file { ProgressView() }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onChange(of: preview.failed) { _, failed in
            guard failed == attachment.file else { return }
            AccessibilityNotification.Announcement(String(localized: .Reader.fileFailed)).post()
        }
    }
}

extension Attachment {
    var systemImage: String {
        let type = UTType(filenameExtension: (file.name as NSString).pathExtension) ?? .data
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "play.rectangle" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .pdf) { return "text.document" }
        return "document"
    }
}
