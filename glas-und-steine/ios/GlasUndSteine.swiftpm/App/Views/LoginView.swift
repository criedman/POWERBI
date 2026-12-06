import SwiftUI

/// Anmeldung. Vorläufig per E-Mail (Entwicklungs-Login des Backends);
/// später „Sign in with Apple“ / Microsoft.
struct LoginView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("serverURL") private var serverURL = "http://localhost:3000"
    @AppStorage("lastEmail") private var email = ""
    @AppStorage("lastName") private var name = ""
    @State private var serverDraft = ""
    @State private var busy = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 24) {
                    header
                    VStack(spacing: 14) {
                        TextField("Dein Name", text: $name)
                            .textContentType(.name)
                        TextField("E-Mail", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            busy = true
                            Task {
                                await store.devLogin(email: email, displayName: name)
                                busy = false
                            }
                        } label: {
                            Group {
                                if busy { ProgressView() } else { Text("Anmelden") }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .prominentGlassButton()
                        .controlSize(.large)
                        .disabled(busy || name.isEmpty || !email.contains("@"))

                        if store.hasStoredToken {
                            Button("Erneut verbinden") { Task { await store.bootstrap() } }
                                .glassButton()
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding(24)
                    .glassSurface(in: RoundedRectangle(cornerRadius: 28, style: .continuous))

                    serverSettings
                }
                .padding(24)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { serverDraft = serverURL }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "mountain.2.fill")
                .font(.system(size: 52))
                .foregroundStyle(.teal.gradient)
                .padding(.top, 40)
            Text("Glas & Steine")
                .font(.largeTitle.bold())
            Text("Erst die großen Steine, dann die kleinen – und zuletzt der Sand.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    private var serverSettings: some View {
        DisclosureGroup("Server") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("http://192.168.0.10:3000", text: $serverDraft)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Übernehmen") { serverURL = serverDraft.trimmingCharacters(in: .whitespaces) }
                    .glassButton()
                    .disabled(URL(string: serverDraft) == nil || serverDraft == serverURL)
            }
            .padding(.top, 8)
        }
        .padding(16)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
