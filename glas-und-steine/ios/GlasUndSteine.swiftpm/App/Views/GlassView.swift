import SwiftUI

/// „Das Glas“: Wie voll ist die Woche – und mit was?
struct GlassView: View {
    @Environment(AppStore.self) private var store
    @State private var weekOffset = 0
    @State private var summary: GlassSummary?
    @State private var events: [CalendarEvent] = []

    private var week: DateInterval { Week.interval(offset: weekOffset) }

    private var openBigRocks: [Item] {
        store.items(in: .bigRock).filter { $0.scheduledStart == nil }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                weekSwitcher

                HStack(alignment: .bottom, spacing: 24) {
                    JarView(summary: summary)
                        .frame(width: 160, height: 240)
                    legend
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .glassSurface(in: RoundedRectangle(cornerRadius: 28, style: .continuous))

                if let hint = summary?.hint {
                    Label(hint, systemImage: "lightbulb.max")
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: .orange)
                }

                if !openBigRocks.isEmpty {
                    section("Große Steine ohne Termin", systemImage: ItemSize.bigRock.symbol) {
                        ForEach(openBigRocks) { item in
                            NavigationLink(value: item.id) { ItemRow(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                }

                if !events.isEmpty {
                    section("Outlook diese Woche", systemImage: "calendar") {
                        ForEach(events) { event in
                            HStack {
                                Text(event.subject)
                                Spacer()
                                Text(event.isAllDay
                                     ? event.start.formatted(.dateTime.weekday(.abbreviated))
                                     : event.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(AppBackground())
        .navigationTitle("Das Glas")
        .navigationDestination(for: UUID.self) { ItemDetailView(itemId: $0) }
        .refreshable { await load() }
        .task(id: weekOffset) { await load() }
    }

    private var weekSwitcher: some View {
        HStack {
            Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Vorige Woche")
            Spacer()
            VStack {
                Text("KW \(Week.number(of: week.start))").font(.headline)
                Text("\(week.start.formatted(.dateTime.day().month())) – \(week.end.addingTimeInterval(-1).formatted(.dateTime.day().month()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Nächste Woche")
        }
        .glassButton()
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(ItemSize.allCases) { size in
                let layer = summary?.layer(size)
                VStack(alignment: .leading, spacing: 2) {
                    Label(size.title, systemImage: size.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(size.color)
                    Text(hours(layer?.scheduledMinutes ?? 0) + " eingeplant")
                        .font(.caption)
                    if let open = layer?.unscheduledOpen, open > 0 {
                        Text("\(open) ohne Termin")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let inbox = summary?.inboxCount, inbox > 0 {
                Label("\(inbox) in der Inbox", systemImage: "tray")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<Content: View>(_ title: String, systemImage: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage).font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func hours(_ minutes: Int) -> String {
        let h = Double(minutes) / 60
        return h.formatted(.number.precision(.fractionLength(0...1))) + " h"
    }

    private func load() async {
        guard let household = store.household else { return }
        let range = week
        do {
            summary = try await store.api.glass(householdId: household.id, from: range.start, to: range.end)
        } catch {
            store.errorMessage = error.localizedDescription
        }
        if store.user?.outlookConnected == true {
            events = (try? await store.api.calendarEvents(from: range.start, to: range.end)) ?? []
        } else {
            events = []
        }
    }
}

/// Das gezeichnete Glas: unten große Steine, darüber kleine Steine, oben Sand.
struct JarView: View {
    let summary: GlassSummary?

    var body: some View {
        GeometryReader { geo in
            let shape = UnevenRoundedRectangle(
                topLeadingRadius: 18, bottomLeadingRadius: 36, bottomTrailingRadius: 36, topTrailingRadius: 18,
                style: .continuous
            )
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    ForEach(ItemSize.allCases.reversed()) { size in
                        Rectangle()
                            .fill(size.color.gradient)
                            .frame(height: geo.size.height * (summary?.fillFraction(size) ?? 0))
                    }
                }
                .animation(.spring(duration: 0.6), value: summary)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            .clipShape(shape)
            .glassSurface(in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.4), lineWidth: 1))
        }
        .accessibilityElement()
        .accessibilityLabel("Glas")
        .accessibilityValue(accessibilityText)
    }

    private var accessibilityText: String {
        ItemSize.allCases
            .map { "\($0.title) \(Int(((summary?.fillFraction($0) ?? 0) * 100).rounded())) Prozent" }
            .joined(separator: ", ")
    }
}
