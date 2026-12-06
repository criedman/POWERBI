import SwiftUI

/// Eine Zeile bzw. Karte für einen Eintrag.
struct ItemRow: View {
    @Environment(AppStore.self) private var store
    let item: Item
    var showSize = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                Task { await store.toggleDone(item) }
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Als offen markieren" : "Als erledigt markieren")

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body.weight(.medium))
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                meta
            }

            Spacer(minLength: 0)

            if item.isPrivate {
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Privat")
            }
            if showSize, let size = item.size {
                Image(systemName: size.symbol).foregroundStyle(size.color)
                    .accessibilityLabel(size.singular)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var meta: some View {
        let topic = store.topic(item.topicId)
        let circle = store.circle(item.circleId)
        let checklistOpen = item.checklist.filter { !$0.done }.count
        if topic != nil || circle != nil || item.scheduledStart != nil || !item.checklist.isEmpty {
            HStack(spacing: 8) {
                if let topic {
                    Label(topic.name, systemImage: topic.icon ?? "tag")
                        .foregroundStyle(Color(hex: topic.color) ?? .secondary)
                }
                if let circle {
                    Label(circle.name, systemImage: circle.icon ?? "person")
                }
                if let start = item.scheduledStart {
                    Label(start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()),
                          systemImage: "calendar")
                }
                if !item.checklist.isEmpty {
                    Label("\(item.checklist.count - checklistOpen)/\(item.checklist.count)", systemImage: "checklist")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
        }
    }
}

/// Menü-Einträge zum Einsortieren in einen Bucket.
struct MoveToBucketButtons: View {
    @Environment(AppStore.self) private var store
    let item: Item

    var body: some View {
        ForEach(ItemSize.allCases) { size in
            if item.size != size {
                Button {
                    Task { await store.move(item, to: size) }
                } label: {
                    Label(size.singular, systemImage: size.symbol)
                }
            }
        }
        if item.size != nil {
            Button {
                Task { await store.move(item, to: nil) }
            } label: {
                Label("Zurück in die Inbox", systemImage: "tray")
            }
        }
    }
}
