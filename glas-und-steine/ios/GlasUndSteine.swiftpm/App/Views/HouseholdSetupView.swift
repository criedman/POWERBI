import SwiftUI

/// Erster Start: gemeinsamen Haushalt anlegen oder mit Code beitreten.
struct HouseholdSetupView: View {
    @Environment(AppStore.self) private var store
    @State private var name = ""
    @State private var inviteCode = ""

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 20) {
                    Text("Euer gemeinsames Glas")
                        .font(.largeTitle.bold())
                        .padding(.top, 40)
                    Text("Lege einen Haushalt an und teile den Einladungscode mit deinem Partner – oder tritt mit einem Code bei.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)

                    card(title: "Neuen Haushalt anlegen", systemImage: "house") {
                        TextField("z. B. Christoph & Eva", text: $name)
                        Button("Anlegen") { Task { await store.createHousehold(name: name) } }
                            .prominentGlassButton()
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    card(title: "Mit Code beitreten", systemImage: "person.2") {
                        TextField("Einladungscode", text: $inviteCode)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Beitreten") { Task { await store.joinHousehold(inviteCode: inviteCode) } }
                            .glassButton()
                            .disabled(inviteCode.count < 4)
                    }

                    Button("Abmelden", role: .destructive) { store.logout() }
                        .padding(.top)
                }
                .textFieldStyle(.roundedBorder)
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func card<Content: View>(title: String, systemImage: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage).font(.headline)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
