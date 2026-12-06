import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("serverURL") private var serverURL = "http://localhost:3000"
    @State private var newTopic = ""
    @State private var newCircle = ""

    var body: some View {
        Form {
            if let user = store.user {
                Section("Ich") {
                    LabeledContent("Name", value: user.displayName)
                    LabeledContent("E-Mail", value: user.email)
                }
            }

            if let household = store.household {
                Section("Haushalt „\(household.name)“") {
                    ForEach(household.members) { member in
                        Label(member.displayName, systemImage: member.role == "owner" ? "star.circle" : "person.circle")
                    }
                    LabeledContent("Einladungscode") {
                        Text(household.inviteCode).monospaced().textSelection(.enabled)
                    }
                    ShareLink(
                        item: "Tritt unserem Haushalt in „Glas & Steine“ bei – Einladungscode: \(household.inviteCode)"
                    ) {
                        Label("Partner/in einladen", systemImage: "person.badge.plus")
                    }
                }

                Section("Themen") {
                    ForEach(household.topics) { topic in
                        Label(topic.name, systemImage: topic.icon ?? "tag")
                            .foregroundStyle(Color(hex: topic.color) ?? .primary)
                    }
                    addRow(placeholder: "Neues Thema", text: $newTopic) {
                        await store.addTopic(name: $0, icon: nil, color: nil)
                    }
                }

                Section("Mit wem?") {
                    ForEach(household.circles) { circle in
                        Label(circle.name, systemImage: circle.icon ?? "person")
                    }
                    addRow(placeholder: "Neuer Kreis (z. B. Verein)", text: $newCircle) {
                        await store.addCircle(name: $0, icon: nil)
                    }
                }
            }

            Section {
                if store.user?.outlookConnected == true {
                    Label("Outlook ist verbunden", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("Outlook trennen", role: .destructive) {
                        Task {
                            try? await store.api.disconnectOutlook()
                            await store.refreshUser()
                        }
                    }
                } else {
                    Button {
                        Task {
                            do {
                                openURL(try await store.api.outlookConnectURL())
                            } catch {
                                store.errorMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        Label("Mit Outlook verbinden", systemImage: "calendar.badge.plus")
                    }
                }
            } header: {
                Text("Outlook-Kalender")
            } footer: {
                Text("Öffnet die Microsoft-Anmeldung im Browser. Danach zurück in die App wechseln.")
            }

            Section("Server") {
                LabeledContent("Adresse", value: serverURL)
                Button("Abmelden", role: .destructive) { store.logout() }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Einstellungen")
        // Nach der Rückkehr aus dem Browser den Outlook-Status aktualisieren
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refreshUser() } }
        }
    }

    private func addRow(placeholder: String, text: Binding<String>, action: @escaping (String) async -> Void) -> some View {
        HStack {
            TextField(placeholder, text: text)
            Button {
                let value = text.wrappedValue.trimmingCharacters(in: .whitespaces)
                text.wrappedValue = ""
                Task { await action(value) }
            } label: {
                Image(systemName: "plus.circle.fill")
            }
            .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}
