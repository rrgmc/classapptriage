import SwiftUI
import TriageKit

/// Tells about a newer version, once for each version. It waits for the other sheets of the window.
struct UpdateNotice: ViewModifier {
    let window: MainWindowModel
    private var updates: AppUpdates { window.services.updates }

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresented) {
            if let update = updates.announced { UpdateSheet(updates: updates, update: update) }
        }
    }

    private var isPresented: Binding<Bool> {
        Binding {
            updates.announced != nil && !window.isSigningIn && !window.isLoggingOut && window.ruleDraft == nil
        } set: { _ in
            // Only the buttons answer the notice.
        }
    }
}

private struct UpdateSheet: View {
    let updates: AppUpdates
    let update: AppUpdate
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(.Updates.available(version: update.version)).font(.headline)
                Text(.Updates.current(version: updates.currentVersion)).foregroundStyle(.secondary)
            }
            if !update.notes.isEmpty {
                ScrollView {
                    Text(verbatim: update.notes)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(height: 180)
                .background(.quinary, in: .rect(cornerRadius: 8))
            }
            HStack {
                Spacer()
                Button(.Updates.later, role: .cancel) { updates.dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(.Updates.download) {
                    openURL(update.downloadURL)
                    updates.dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}

/// The switch in the General pane, with the newest version that is known.
struct UpdatesSection: View {
    let updates: AppUpdates
    @Environment(\.openURL) private var openURL

    var body: some View {
        if updates.canCheck {
            Section {
                Toggle(.Updates.check, isOn: Binding { updates.isEnabled } set: { isOn in
                    Task { await updates.setEnabled(isOn) }
                })
                if let newest = updates.newest {
                    LabeledContent {
                        Button(.Updates.download) {
                            openURL(newest.downloadURL)
                            updates.dismiss()
                        }
                    } label: {
                        Text(.Updates.available(version: newest.version))
                    }
                }
            } footer: {
                Text(.Updates.checkHelp)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
