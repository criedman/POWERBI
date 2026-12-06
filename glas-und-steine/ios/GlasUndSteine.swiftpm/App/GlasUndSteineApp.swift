import SwiftUI

@main
struct GlasUndSteineApp: App {
    /// Adresse des Backends. Fürs Testen im WLAN z. B. http://192.168.0.10:3000
    @AppStorage("serverURL") private var serverURL = "http://localhost:3000"

    var body: some Scene {
        WindowGroup {
            AppRoot(serverURL: serverURL)
                .id(serverURL) // neuer Server → frischer Zustand
        }
    }
}

/// Hält den App-Zustand für genau einen Server.
struct AppRoot: View {
    @State private var store: AppStore

    init(serverURL: String) {
        let url = URL(string: serverURL) ?? URL(string: "http://localhost:3000")!
        _store = State(initialValue: AppStore(
            api: APIClient(baseURL: url),
            tokenStorage: KeychainTokenStorage(account: serverURL)
        ))
    }

    var body: some View {
        RootView()
            .environment(store)
            .task { await store.bootstrap() }
    }
}
