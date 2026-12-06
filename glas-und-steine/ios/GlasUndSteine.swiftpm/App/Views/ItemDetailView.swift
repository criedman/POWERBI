import SwiftUI

/// Detailansicht: ausarbeiten, einsortieren, Termin anlegen, kommentieren.
struct ItemDetailView: View {
    @Environment(AppStore.self) private var store
    let itemId: UUID

    var body: some View {
        if let item = store.items[itemId] {
            ItemEditor(item: item)
        } else {
            ContentUnavailableView("Eintrag nicht mehr vorhanden", systemImage: "questionmark.folder")
        }
    }
}

private struct ItemEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: Item

    @State private var title = ""
    @State private var notes = ""
    @State private var newChecklistText = ""
    @State private var comments: [Comment] = []
    @State private var newComment = ""
    @State private var showSchedule = false
    @State private var icsFile: URL?

    var body: some View {
        Form {
            Section {
                TextField("Titel", text: $title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .onSubmit(saveText)
                TextField("Notizen", text: $notes, axis: .vertical)
                    .lineLimit(3...12)
            }

            classification
            checklist
            schedule
            commentsSection

            Section {
                Button("Eintrag löschen", role: .destructive) {
                    Task {
                        await store.delete(item)
                        dismiss()
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(item.size?.singular ?? "Inbox")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            title = item.title
            notes = item.notes
        }
        .onDisappear(perform: saveText)
        .task { await loadComments() }
        .sheet(isPresented: $showSchedule) {
            ScheduleSheet(item: item)
        }
    }

    // MARK: Abschnitte

    private var classification: some View {
        Section("Einordnung") {
            Picker("Größe", selection: binding(\.size) { var p = ItemPatch(); p.size = .some($0); return p }) {
                Label("Inbox", systemImage: "tray").tag(ItemSize?.none)
                ForEach(ItemSize.allCases) { size in
                    Label(size.singular, systemImage: size.symbol).tag(Optional(size))
                }
            }
            Picker("Status", selection: binding(\.status) { var p = ItemPatch(); p.status = $0; return p }) {
                ForEach(ItemStatus.allCases) { status in
                    Label(status.title, systemImage: status.symbol).tag(status)
                }
            }
            Picker("Thema", selection: binding(\.topicId) { var p = ItemPatch(); p.topicId = .some($0); return p }) {
                Text("Kein Thema").tag(UUID?.none)
                ForEach(store.household?.topics ?? []) { topic in
                    Label(topic.name, systemImage: topic.icon ?? "tag").tag(Optional(topic.id))
                }
            }
            Picker("Mit", selection: binding(\.circleId) { var p = ItemPatch(); p.circleId = .some($0); return p }) {
                Text("Offen").tag(UUID?.none)
                ForEach(store.household?.circles ?? []) { circle in
                    Label(circle.name, systemImage: circle.icon ?? "person").tag(Optional(circle.id))
                }
            }
            Picker("Verantwortlich", selection: binding(\.assigneeId) { var p = ItemPatch(); p.assigneeId = .some($0); return p }) {
                Text("Niemand").tag(UUID?.none)
                ForEach(store.household?.members ?? []) { member in
                    Text(member.displayName).tag(Optional(member.id))
                }
            }
            if item.createdBy == store.user?.id {
                Toggle(isOn: binding(\.isPrivate) { var p = ItemPatch(); p.isPrivate = $0; return p }) {
                    Label("Nur für mich", systemImage: "lock")
                }
            }
            dueDate
        }
    }

    @ViewBuilder
    private var dueDate: some View {
        let hasDue = Binding(
            get: { item.dueDate != nil },
            set: { on in
                var p = ItemPatch()
                p.dueDate = .some(on ? DayString.string(from: Date()) : nil)
                Task { await store.update(item, p) }
            }
        )
        Toggle(isOn: hasDue) { Label("Fällig am", systemImage: "flag") }
        if let due = item.dueDate, let date = DayString.date(from: due) {
            DatePicker("Datum", selection: Binding(
                get: { date },
                set: { new in
                    var p = ItemPatch()
                    p.dueDate = .some(DayString.string(from: new))
                    Task { await store.update(item, p) }
                }
            ), displayedComponents: .date)
        }
    }

    private var checklist: some View {
        Section("Checkliste") {
            ForEach(Array(item.checklist.enumerated()), id: \.offset) { index, entry in
                Button {
                    var list = item.checklist
                    list[index].done.toggle()
                    updateChecklist(list)
                } label: {
                    Label(entry.text, systemImage: entry.done ? "checkmark.square.fill" : "square")
                        .foregroundStyle(entry.done ? .secondary : .primary)
                }
            }
            .onDelete { offsets in
                var list = item.checklist
                list.remove(atOffsets: offsets)
                updateChecklist(list)
            }
            HStack {
                TextField("Neuer Punkt", text: $newChecklistText)
                    .onSubmit(addChecklistEntry)
                Button(action: addChecklistEntry) { Image(systemName: "plus.circle.fill") }
                    .disabled(newChecklistText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var schedule: some View {
        Section("Termin") {
            if let start = item.scheduledStart {
                LabeledContent("Geplant") {
                    Text(scheduleText(start: start, end: item.scheduledEnd))
                }
            }
            Button {
                saveText()
                showSchedule = true
            } label: {
                Label(item.scheduledStart == nil ? "In Outlook eintragen" : "Outlook-Termin ändern",
                      systemImage: "calendar.badge.plus")
            }
            if let icsFile {
                ShareLink(item: icsFile) {
                    Label("Kalenderdatei (.ics) teilen", systemImage: "square.and.arrow.up")
                }
            } else if item.scheduledStart != nil {
                Button {
                    Task { await prepareIcs() }
                } label: {
                    Label("Als .ics exportieren", systemImage: "doc.badge.arrow.up")
                }
            }
        }
    }

    private var commentsSection: some View {
        Section("Kommentare") {
            ForEach(comments) { comment in
                VStack(alignment: .leading, spacing: 2) {
                    Text(comment.authorName ?? "?").font(.caption.weight(.semibold))
                    Text(comment.body)
                    Text(comment.createdAt.formatted(.relative(presentation: .named)))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                TextField("Kommentar …", text: $newComment, axis: .vertical)
                Button {
                    Task { await sendComment() }
                } label: {
                    Image(systemName: "paperplane.fill")
                }
                .disabled(newComment.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Aktionen

    /// Binding, das bei Änderung sofort einen Patch an den Server schickt.
    private func binding<T>(_ keyPath: KeyPath<Item, T>, _ makePatch: @escaping (T) -> ItemPatch) -> Binding<T> {
        Binding(
            get: { (store.items[item.id] ?? item)[keyPath: keyPath] },
            set: { value in Task { await store.update(item, makePatch(value)) } }
        )
    }

    private func saveText() {
        var patch = ItemPatch()
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed != item.title { patch.title = trimmed }
        if notes != item.notes { patch.notes = notes }
        guard !patch.isEmpty else { return }
        Task { await store.update(item, patch) }
    }

    private func updateChecklist(_ list: [ChecklistEntry]) {
        var patch = ItemPatch()
        patch.checklist = list
        Task { await store.update(item, patch) }
    }

    private func addChecklistEntry() {
        let text = newChecklistText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        newChecklistText = ""
        updateChecklist(item.checklist + [ChecklistEntry(text: text)])
    }

    private func loadComments() async {
        comments = (try? await store.api.comments(itemId: item.id)) ?? []
    }

    private func sendComment() async {
        let text = newComment
        newComment = ""
        if let comment = try? await store.api.addComment(itemId: item.id, body: text) {
            comments.append(comment)
        }
    }

    private func prepareIcs() async {
        do {
            let data = try await store.api.icsData(itemId: item.id)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(item.title.prefix(40)).ics")
            try data.write(to: url)
            icsFile = url
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }

    private func scheduleText(start: Date, end: Date?) -> String {
        let day = start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let from = start.formatted(.dateTime.hour().minute())
        guard let end else { return "\(day), \(from)" }
        return "\(day), \(from)–\(end.formatted(.dateTime.hour().minute()))"
    }
}

/// Termin für einen Eintrag in Outlook anlegen.
struct ScheduleSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let item: Item

    @State private var start: Date
    @State private var end: Date
    @State private var inviteHousehold = true
    @State private var busy = false

    init(item: Item) {
        self.item = item
        let s = item.scheduledStart ?? nextFullHour()
        _start = State(initialValue: s)
        _end = State(initialValue: item.scheduledEnd ?? s.addingTimeInterval(3600))
    }

    private var partnerNames: String {
        (store.household?.members ?? [])
            .filter { $0.id != store.user?.id }
            .map(\.displayName)
            .joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.title).font(.headline)
                    if let size = item.size {
                        Label(size.singular, systemImage: size.symbol).foregroundStyle(size.color)
                    }
                }
                Section("Wann?") {
                    DatePicker("Beginn", selection: $start)
                    DatePicker("Ende", selection: $end, in: start...)
                }
                if !partnerNames.isEmpty {
                    Section {
                        Toggle("\(partnerNames) einladen", isOn: $inviteHousehold)
                    }
                }
                if store.user?.outlookConnected != true {
                    Section {
                        Label("Outlook ist noch nicht verbunden – das geht in den Einstellungen.",
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("In Outlook eintragen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        busy = true
                        Task {
                            let link = await store.scheduleInOutlook(item, start: start, end: end, inviteHousehold: inviteHousehold)
                            busy = false
                            if store.errorMessage == nil {
                                dismiss()
                                if let link { openURL(link) }
                            }
                        }
                    } label: {
                        if busy { ProgressView() } else { Text("Eintragen") }
                    }
                    .disabled(busy || end <= start || store.user?.outlookConnected != true)
                }
            }
            .onChange(of: start) { old, new in
                // Dauer beibehalten, wenn der Beginn verschoben wird
                end = new.addingTimeInterval(end.timeIntervalSince(old))
            }
        }
        .presentationDetents([.medium, .large])
    }
}
