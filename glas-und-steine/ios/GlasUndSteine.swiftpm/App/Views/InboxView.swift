import SwiftUI

/// Ideen-Eingang: schnell erfassen, später einsortieren.
struct InboxView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            ForEach(store.inbox) { item in
                NavigationLink(value: item.id) {
                    ItemRow(item: item)
                }
                .draggable(item.id.uuidString)
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    ForEach(ItemSize.allCases) { size in
                        Button {
                            Task { await store.move(item, to: size) }
                        } label: {
                            Label(size.singular, systemImage: size.symbol)
                        }
                        .tint(size.color)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await store.delete(item) }
                    } label: {
                        Label("Löschen", systemImage: "trash")
                    }
                }
                .contextMenu { MoveToBucketButtons(item: item) }
            }
        }
        .overlay {
            if store.inbox.isEmpty {
                ContentUnavailableView(
                    "Inbox ist leer",
                    systemImage: "tray",
                    description: Text("Neue Ideen unten eintippen – einsortiert wird später.")
                )
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Inbox")
        .navigationDestination(for: UUID.self) { ItemDetailView(itemId: $0) }
        .refreshable { await store.sync() }
        .safeAreaInset(edge: .bottom) {
            QuickCaptureBar()
        }
    }
}

/// Eingabezeile für neue Ideen (eine Zeile, Enter = speichern).
struct QuickCaptureBar: View {
    @Environment(AppStore.self) private var store
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lightbulb")
                .foregroundStyle(.secondary)
            TextField("Neue Idee …", text: $text)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
            Button(action: save) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Idee speichern")
            .keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassSurface(in: Capsule(), interactive: true)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func save() {
        let title = text
        text = ""
        focused = true // für die nächste Idee offen lassen
        Task { await store.capture(title) }
    }
}
