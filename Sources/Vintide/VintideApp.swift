import SwiftUI

@main
struct VintideApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .frame(minWidth: 760, minHeight: 480)
                .tint(Color(red: 0.70, green: 0.16, blue: 0.11))
                .task { store.checkForUpdates() }
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Windows App…") {
                    store.chooseExecutable()
                }
                .keyboardShortcut("o")
            }
        }

        Settings {
            EngineSettingsView(store: store)
                .frame(width: 520)
                .padding(24)
        }
    }
}
