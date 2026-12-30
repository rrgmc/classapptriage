#if DEBUG
    import InventedClassApp
    import SwiftUI

    /// A menu that makes the invented server misbehave. Its words are only in English.
    struct InventedCommands: Commands {
        var body: some Commands {
            if InventedMode.isOn {
                CommandMenu(Text(verbatim: "Invented")) { InventedMenuItems(server: InventedMode.server) }
            }
        }
    }

    private struct InventedMenuItems: View {
        let server: InventedServer
        @State private var behavior = InventedMode.server.behavior

        var body: some View {
            Toggle(isOn: binding(\.isOffline)) { Text(verbatim: "No Connection") }
            Toggle(isOn: isSlow) { Text(verbatim: "Slow Answers") }
            Toggle(isOn: binding(\.isSessionExpired)) { Text(verbatim: "Expired Session") }
            Toggle(isOn: binding(\.rejectsChanges)) { Text(verbatim: "Reject Changes") }
            Divider()
            Button { server.update { $0.addNewMessage(summary: "Mensagem nova: importante") } } label: {
                Text(verbatim: "Add New Important Message")
            }
            Button { server.update { $0.addNewMessage(summary: "Rotina: mensagem nova") } } label: {
                Text(verbatim: "Add New Routine Message")
            }
        }

        private func binding(_ key: WritableKeyPath<InventedServer.Behavior, Bool>) -> Binding<Bool> {
            Binding {
                behavior[keyPath: key]
            } set: { value in
                var changed = server.behavior
                changed[keyPath: key] = value
                server.behavior = changed
                behavior = changed
            }
        }

        private var isSlow: Binding<Bool> {
            Binding {
                behavior.delay > .seconds(1)
            } set: { value in
                var changed = server.behavior
                changed.delay = value ? .seconds(3) : .milliseconds(150)
                server.behavior = changed
                behavior = changed
            }
        }
    }
#endif
