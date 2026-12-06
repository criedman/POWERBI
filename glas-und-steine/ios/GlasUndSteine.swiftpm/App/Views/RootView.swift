import SwiftUI

struct RootView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            switch store.phase {
            case .loggedOut:
                LoginView()
            case .needsHousehold:
                HouseholdSetupView()
            case .ready:
                MainTabView()
            }
        }
        .alert(
            "Hoppla",
            isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
