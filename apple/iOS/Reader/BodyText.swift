import SwiftUI
import TriageKit
import UIKit

/// A part of a message's text. It is a text view of the system, because a SwiftUI `Text` has no indented lists
/// and lets people select only all of the text.
struct BodyText: UIViewRepresentable {
    let text: AttributedString

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: true)
        view.isEditable = false
        // It is as tall as its text. The message scrolls.
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let category = UIContentSizeCategory(context.environment.dynamicTypeSize)
        let size = UIFont.preferredFont(
            forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category)
        ).pointSize
        let styled = BodyStyle.attributedString(for: text, size: size)
        // The same text again would lose what the person selected.
        if !view.attributedText.isEqual(to: styled) { view.attributedText = styled }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: UITextView, context: Context) -> CGSize? {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        guard width > 0, width.isFinite else { return nil }
        let height = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: height.rounded(.up))
    }
}
