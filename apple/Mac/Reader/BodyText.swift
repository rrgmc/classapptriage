import AppKit
import SwiftUI
import TriageKit

/// A part of a message's text. It is a text view of the system, because a SwiftUI `Text` has no indented
/// lists and offers less for selected text, such as Look Up and the Services menu.
struct BodyText: NSViewRepresentable {
    let text: AttributedString

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        let styled = BodyStyle.attributedString(for: text, size: BodyStyle.bodySize)
        if view.textStorage?.isEqual(to: styled) != true { view.textStorage?.setAttributedString(styled) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSTextView, context: Context) -> CGSize? {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 600, height: 0)).width
        guard width > 0, width.isFinite, let layout = view.textLayoutManager, let container = view.textContainer
        else { return nil }
        if container.size.width != width { container.size = CGSize(width: width, height: 0) }
        layout.ensureLayout(for: layout.documentRange)
        return CGSize(width: width, height: layout.usageBoundsForTextContainer.maxY.rounded(.up))
    }
}
