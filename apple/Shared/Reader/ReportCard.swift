import ClassApp
import SwiftUI
import TriageKit

/// A report of the school: rows of a name and its values. With the largest letters of an iPhone, the values go
/// below the name.
struct ReportCard: View {
    let report: Report
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters

    #if os(macOS)
        private let insets = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        private static let speaksRows = false
    #else
        // The box already has the margins of the system.
        private let insets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0)
        // On an iPhone, the two texts of a row in a grid do not combine.
        private static let speaksRows = true
    #endif

    var body: some View {
        let results = Array(report.results.enumerated())
        GroupBox {
            Group {
                if hasLargestLetters {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(results, id: \.offset) { index, result in
                            if index > 0 { Divider() }
                            VStack(alignment: .leading, spacing: 2) { cells(of: result) }
                                .accessibilityElement(children: .combine)
                        }
                    }
                } else {
                    Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                        ForEach(results, id: \.offset) { index, result in
                            if index > 0 { Divider() }
                            GridRow { cells(of: result, speaksRow: Self.speaksRows) }
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding(insets)
        } label: {
            Label { Text(verbatim: report.name) } icon: { Image(systemName: "list.clipboard") }
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// With `speaksRow`, VoiceOver says both texts at once.
    @ViewBuilder private func cells(of result: ReportResult, speaksRow: Bool = false) -> some View {
        Text(verbatim: result.name)
            .foregroundStyle(.secondary)
            .accessibilityHidden(speaksRow)
        Text(verbatim: result.displayValue)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(
                Text(verbatim: speaksRow ? "\(result.name), \(result.displayValue)" : result.displayValue))
    }
}
