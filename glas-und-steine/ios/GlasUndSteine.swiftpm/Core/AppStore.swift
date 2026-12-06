import Foundation
import Observation

/// Speicherort für den Login-Token (in der App: Keychain, in Tests: Speicher).
public protocol TokenStorage: AnyObject {
    var token: String? { get set }
}

public final class InMemoryTokenStorage: TokenStorage {
    public var token: String?
    public init(token: String? = nil) { self.token = token }
}

/// Zentraler Zustand der App. Views lesen daraus und rufen die Aktionen auf.
@MainActor
@Observable
public final class AppStore {
    public enum Phase: Equatable {
        case loggedOut
        case needsHousehold
        case ready
    }

    public private(set) var phase: Phase = .loggedOut
    public private(set) var user: User?
    public private(set) var household: HouseholdDetail?
    public private(set) var items: [UUID: Item] = [:]
    public private(set) var isSyncing = false
    public var errorMessage: String?

    public let api: APIClient
    private let tokenStorage: TokenStorage
    private var lastServerTime: Date?

    public init(api: APIClient, tokenStorage: TokenStorage) {
        self.api = api
        self.tokenStorage = tokenStorage
        api.token = tokenStorage.token
    }

    // MARK: Abgeleitete Listen

    public var inbox: [Item] {
        sorted(items.values.filter { $0.isInInbox && !$0.isDone })
    }

    public func items(in size: ItemSize, topic: UUID? = nil, circle: UUID? = nil, includeDone: Bool = false) -> [Item] {
        sorted(items.values.filter {
            $0.size == size
                && (includeDone || !$0.isDone)
                && (topic == nil || $0.topicId == topic)
                && (circle == nil || $0.circleId == circle)
        })
    }

    public func topic(_ id: UUID?) -> Topic? {
        guard let id else { return nil }
        return household?.topics.first { $0.id == id }
    }

    public func circle(_ id: UUID?) -> PeopleCircle? {
        guard let id else { return nil }
        return household?.circles.first { $0.id == id }
    }

    public func member(_ id: UUID?) -> Member? {
        guard let id else { return nil }
        return household?.members.first { $0.id == id }
    }

    private func sorted(_ list: [Item]) -> [Item] {
        list.sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    // MARK: Start & Anmeldung

    /// Beim App-Start: vorhandenen Token prüfen und Daten laden.
    public func bootstrap() async {
        guard api.token != nil else {
            phase = .loggedOut
            return
        }
        await run {
            self.user = try await self.api.me()
            try await self.loadHousehold()
        }
        // Netzwerkfehler: Token behalten, damit „Erneut versuchen“ funktioniert
    }

    public var hasStoredToken: Bool { api.token != nil }

    public func devLogin(email: String, displayName: String) async {
        await run {
            let response = try await self.api.devLogin(email: email, displayName: displayName)
            self.api.token = response.token
            self.tokenStorage.token = response.token
            self.user = response.user
            try await self.loadHousehold()
        }
    }

    public func logout() {
        api.token = nil
        tokenStorage.token = nil
        user = nil
        household = nil
        items = [:]
        lastServerTime = nil
        phase = .loggedOut
    }

    public func createHousehold(name: String) async {
        await run {
            _ = try await self.api.createHousehold(name: name)
            try await self.loadHousehold()
        }
    }

    public func joinHousehold(inviteCode: String) async {
        await run {
            _ = try await self.api.joinHousehold(inviteCode: inviteCode.trimmingCharacters(in: .whitespaces))
            try await self.loadHousehold()
        }
    }

    private func loadHousehold() async throws {
        guard let first = try await api.households().first else {
            phase = .needsHousehold
            return
        }
        household = try await api.household(first.id)
        items = [:]
        lastServerTime = nil
        try await pullChanges()
        phase = .ready
    }

    // MARK: Synchronisation

    /// Holt Änderungen seit dem letzten Abgleich (beim ersten Mal: alles).
    public func sync() async {
        guard phase == .ready, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        await run { try await self.pullChanges() }
    }

    func pullChanges() async throws {
        guard let household else { return }
        let response = try await api.items(householdId: household.id, updatedSince: lastServerTime)
        merge(response.items)
        lastServerTime = response.serverTime
    }

    func merge(_ changed: [Item]) {
        for item in changed {
            if item.deletedAt != nil {
                items[item.id] = nil
            } else {
                items[item.id] = item
            }
        }
    }

    // MARK: Aktionen

    /// Schnell-Erfassung: landet in der Inbox (oder direkt in einem Bucket).
    @discardableResult
    public func capture(_ title: String, size: ItemSize? = nil) async -> Item? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let household, !trimmed.isEmpty else { return nil }
        var created: Item?
        await run {
            let item = try await self.api.createItem(householdId: household.id, NewItem(title: trimmed, size: size))
            self.items[item.id] = item
            created = item
        }
        return created
    }

    /// Optimistisches Update: UI ändert sich sofort, bei Fehler wird zurückgerollt.
    public func update(_ item: Item, _ patch: ItemPatch) async {
        guard !patch.isEmpty else { return }
        let previous = items[item.id]
        items[item.id] = patch.applied(to: previous ?? item)
        await run(onError: { self.items[item.id] = previous }) {
            self.items[item.id] = try await self.api.updateItem(item.id, patch)
        }
    }

    /// In einen Bucket verschieben (`nil` = zurück in die Inbox).
    public func move(_ item: Item, to size: ItemSize?) async {
        var patch = ItemPatch()
        patch.size = .some(size)
        await update(item, patch)
    }

    public func toggleDone(_ item: Item) async {
        var patch = ItemPatch()
        patch.status = item.isDone ? .idea : .done
        await update(item, patch)
    }

    public func delete(_ item: Item) async {
        let previous = items[item.id]
        items[item.id] = nil
        await run(onError: { self.items[item.id] = previous }) {
            try await self.api.deleteItem(item.id)
        }
    }

    public func addTopic(name: String, icon: String?, color: String?) async {
        guard let id = household?.id else { return }
        await run {
            let topic = try await self.api.createTopic(householdId: id, name: name, icon: icon, color: color)
            self.household?.topics.append(topic)
        }
    }

    public func addCircle(name: String, icon: String?) async {
        guard let id = household?.id else { return }
        await run {
            let circle = try await self.api.createCircle(householdId: id, name: name, icon: icon)
            self.household?.circles.append(circle)
        }
    }

    /// Termin in Outlook anlegen bzw. aktualisieren; liefert den Link zum Termin.
    public func scheduleInOutlook(_ item: Item, start: Date, end: Date, inviteHousehold: Bool) async -> URL? {
        var link: URL?
        await run {
            let result = try await self.api.createCalendarEvent(
                itemId: item.id, start: start, end: end, inviteHousehold: inviteHousehold
            )
            self.items[item.id] = result.item
            link = result.event.webLink.flatMap(URL.init(string:))
        }
        return link
    }

    public func refreshUser() async {
        await run { self.user = try await self.api.me() }
    }

    // MARK: Fehlerbehandlung

    private func run(onError: (() -> Void)? = nil, _ work: () async throws -> Void) async {
        do {
            try await work()
        } catch APIError.notAuthenticated {
            onError?()
            logout()
        } catch {
            onError?()
            errorMessage = error.localizedDescription
        }
    }
}
