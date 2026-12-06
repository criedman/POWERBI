import SwiftUI

enum AppTab: Hashable {
    case inbox, stones, glass, settings
}

/// iPhone: Tab-Bar · iPad: Sidebar (sidebarAdaptable)
struct MainTabView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .inbox

    var body: some View {
        TabView(selection: $tab) {
            Tab("Inbox", systemImage: "tray", value: AppTab.inbox) {
                NavigationStack { InboxView() }
            }
            .badge(store.inbox.count)

            Tab("Steine", systemImage: "mountain.2", value: AppTab.stones) {
                NavigationStack { BoardView() }
            }

            Tab("Glas", systemImage: "waterbottle", value: AppTab.glass) {
                NavigationStack { GlassView() }
            }

            Tab("Einstellungen", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .minimizingTabBar()
        // Regelmäßig abgleichen, solange die App im Vordergrund ist
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await store.sync()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }
}
