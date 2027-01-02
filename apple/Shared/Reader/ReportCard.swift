import ClassApp
import SwiftUI
import TriageKit

/// A report of the school: rows of a name and its values.
struct ReportCard: View {
    let report: Report

    var body: some View {
        GroupBox {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(Array(report.results.enumerated()), id: \.offset) { index, result in
                    if index > 0 { Divider() }
                    GridRow {
                        Text(verbatim: result.name)
                            .foregroundStyle(.secondary)
                        Text(verbatim: result.displayValue)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(8)
        } label: {
            Label { Text(verbatim: report.name) } icon: { Image(systemName: "list.clipboard") }
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
