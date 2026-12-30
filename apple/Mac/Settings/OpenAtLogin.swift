import AppKit
import ServiceManagement
import SwiftUI

enum LoginItemState: Hashable {
    case off
    case on
    /// The person has to allow it in the System Settings.
    case needsApproval
}

/// Whether macOS opens the app when the person logs in. macOS keeps the state, and the person can also
/// change it in the System Settings. Tests and invented data use another one, which changes nothing.
protocol LoginItem: AnyObject {
    var state: LoginItemState { get }
    func setOn(_ isOn: Bool) throws
    func openSystemSettings()
}

final class SystemLoginItem: LoginItem {
    var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    func setOn(_ isOn: Bool) throws {
        if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// The state of the login item for the settings.
@Observable
final class OpenAtLoginModel {
    private(set) var state = LoginItemState.off
    private(set) var hasProblem = false
    @ObservationIgnored let item: any LoginItem

    init(item: (any LoginItem)? = nil) { self.item = item ?? Self.defaultItem() }

    private static func defaultItem() -> any LoginItem {
        #if DEBUG
            if InventedMode.isOn { return InventedLoginItem() }
        #endif
        return SystemLoginItem()
    }

    /// Reads the state again, because it can change outside the app.
    func refresh() {
        state = item.state
        hasProblem = false
    }

    func setOn(_ isOn: Bool) {
        let isRefused: Bool
        do {
            try item.setOn(isOn)
            isRefused = false
        } catch {
            isRefused = true
        }
        state = item.state
        // Without the approval, macOS may also report an error, but the state says what to do.
        hasProblem = isRefused && state != .needsApproval
    }
}

/// The switch in the General pane.
struct OpenAtLoginSection: View {
    let model: OpenAtLoginModel

    var body: some View {
        Section {
            Toggle(.Settings.openAtLogin, isOn: Binding { model.state != .off } set: { model.setOn($0) })
            if model.state == .needsApproval {
                HStack(alignment: .firstTextBaseline) {
                    Text(.Settings.loginApproval)
                    Spacer()
                    Button(.Settings.loginSettings) { model.item.openSystemSettings() }
                }
            }
        } footer: {
            Text(model.hasProblem ? .Settings.loginProblem : .Settings.loginHelp)
                .foregroundStyle(model.hasProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        }
        .onAppear { model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }
}
