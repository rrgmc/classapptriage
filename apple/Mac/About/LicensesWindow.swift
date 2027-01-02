import SwiftUI

struct LicensesWindow: View {
    static let id = "licenses"

    var body: some View {
        LicensesList().frame(minWidth: 420, idealWidth: 560, minHeight: 300, idealHeight: 480)
    }
}
