import SwiftUI

/// Die drei Buckets: große Steine, kleine Steine, Sand.
/// iPad (breit): drei Spalten mit Drag & Drop · iPhone: Liste mit Abschnitten.
struct BoardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var topicFilter: UUID?
    @State private var circleFilter: UUID?
    @State private var showDone = false

    var body: some View {
        Group {
            if sizeClass == .regular {
                columns
            } else {
                list
            }
        }
        .background(AppBackground())
        .navigationTitle("Steine")
        .navigationDestination(for: UUID.self) { ItemDetailView(itemId: $0) }
        .refreshable { await store.sync() }
        .toolbar { filterMenu }
    }

    private func items(_ size: ItemSize) -> [Item] {
        store.items(in: size, topic: topicFilter, circle: circleFilter, includeDone: showDone)
    }

    // MARK: iPad

    private var columns: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 16) {
                // Inbox als erste Spalte, damit Ideen direkt hineingezogen werden können
                BucketColumn(size: nil, items: store.inbox)
                    .frame(width: 300)
                ForEach(ItemSize.allCases) { size in
                    BucketColumn(size: size, items: items(size))
                        .frame(width: 340)
                }
            }
            .padding()
        }
    }

    // MARK: iPhone

    private var list: some View {
        List {
            ForEach(ItemSize.allCases) { size in
                Section {
                    ForEach(items(size)) { item in
                        NavigationLink(value: item.id) { ItemRow(item: item) }
                            .contextMenu { MoveToBucketButtons(item: item) }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { await store.delete(item) }
                                } label: {
                                    Label("Löschen", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Label(size.title, systemImage: size.symbol)
                        .foregroundStyle(size.color)
                } footer: {
                    if items(size).isEmpty { Text(size.explanation) }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: Filter

    @ToolbarContentBuilder
    private var filterMenu: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Thema", selection: $topicFilter) {
                    Text("Alle Themen").tag(UUID?.none)
                    ForEach(store.household?.topics ?? []) { topic in
                        Label(topic.name, systemImage: topic.icon ?? "tag").tag(Optional(topic.id))
                    }
                }
                Picker("Mit", selection: $circleFilter) {
                    Text("Alle").tag(UUID?.none)
                    ForEach(store.household?.circles ?? []) { circle in
                        Label(circle.name, systemImage: circle.icon ?? "person").tag(Optional(circle.id))
                    }
                }
                Toggle("Erledigte zeigen", isOn: $showDone)
            } label: {
                Label("Filter", systemImage: topicFilter == nil && circleFilter == nil
                      ? "line.3.horizontal.decrease.circle"
                      : "line.3.horizontal.decrease.circle.fill")
            }
        }
    }
}

/// Eine Spalte (Bucket) mit Ablagefläche für Drag & Drop. `size == nil` = Inbox.
struct BucketColumn: View {
    @Environment(AppStore.self) private var store
    let size: ItemSize?
    let items: [Item]
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(size?.title ?? "Inbox", systemImage: size?.symbol ?? "tray")
                    .font(.headline)
                    .foregroundStyle(size?.color ?? .primary)
                Spacer()
                Text("\(items.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(size?.explanation ?? "Noch nicht einsortiert.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(items) { item in
                        NavigationLink(value: item.id) {
                            ItemRow(item: item)
                                .padding(12)
                                .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true)
                        }
                        .buttonStyle(.plain)
                        .draggable(item.id.uuidString)
                        .contextMenu { MoveToBucketButtons(item: item) }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .glassSurface(
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            tint: isTargeted ? (size?.color ?? .gray).opacity(0.4) : nil
        )
        .dropDestination(for: String.self) { ids, _ in
            let dropped = ids.compactMap(UUID.init(uuidString:)).compactMap { store.items[$0] }
            for item in dropped where item.size != size {
                Task { await store.move(item, to: size) }
            }
            return !dropped.isEmpty
        } isTargeted: { isTargeted = $0 }
    }
}
