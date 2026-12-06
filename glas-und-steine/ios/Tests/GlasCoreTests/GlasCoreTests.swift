import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import GlasCore

let householdId = UUID(uuidString: "e3a325f1-a287-4428-8186-5ab7712a1ecd")!
let itemId = UUID(uuidString: "ff00321f-aac6-4afc-a30b-15c818329954")!
let urlaubTopicId = UUID(uuidString: "99c5947b-2272-4820-a1f3-f261434e11f8")!

/// Netzwerk-Fake: antwortet je nach Methode + Pfad und merkt sich die Anfragen.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    struct Route {
        var status: Int
        var body: String
    }

    private let lock = NSLock()
    private var routes: [String: Route] = [:]
    private(set) var requests: [URLRequest] = []

    /// Legt die Antwort für Methode + Pfad fest (ersetzt eine frühere).
    func on(_ method: String, _ path: String, status: Int = 200, _ body: String) {
        lock.lock(); defer { lock.unlock() }
        routes["\(method) \(path)"] = Route(status: status, body: body)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.lock(); defer { lock.unlock() }
        requests.append(request)
        let key = "\(request.httpMethod ?? "GET") \(request.url!.path)"
        guard let route = routes[key] else {
            return (Data(#"{"error":"keine Route: \#(key)"}"#.utf8), response(request, 404))
        }
        return (Data(route.body.utf8), response(request, route.status))
    }

    func lastBody(_ method: String, _ path: String) -> [String: Any]? {
        lock.lock(); defer { lock.unlock() }
        guard let req = requests.last(where: { $0.httpMethod == method && $0.url?.path == path }),
              let data = req.httpBody else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func response(_ request: URLRequest, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

final class DecodingTests: XCTestCase {
    func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSON.decoder().decode(T.self, from: Data(json.utf8))
    }

    func testDecodesHouseholdWithDefaults() throws {
        let h = try decode(HouseholdDetail.self, Fixtures.household)
        XCTAssertEqual(h.id, householdId)
        XCTAssertEqual(h.name, "Christoph & Eva")
        XCTAssertEqual(h.members.first?.displayName, "Christoph")
        XCTAssertEqual(h.topics.count, 7)
        XCTAssertEqual(h.topics[1].name, "Urlaub & Reisen")
        XCTAssertEqual(h.topics[1].icon, "airplane")
        XCTAssertEqual(h.circles.map(\.name), ["Ich", "Paar", "Familie", "Freunde"])
    }

    func testDecodesInboxItem() throws {
        let item = try decode(Item.self, Fixtures.itemCreated)
        XCTAssertEqual(item.id, itemId)
        XCTAssertTrue(item.isInInbox)
        XCTAssertEqual(item.status, .idea)
        XCTAssertNil(item.scheduledStart)
        XCTAssertNil(item.deletedAt)
    }

    func testDecodesSortedItemWithDatesAndChecklist() throws {
        let item = try decode(Item.self, Fixtures.itemPatched)
        XCTAssertEqual(item.size, .bigRock)
        XCTAssertEqual(item.topicId, urlaubTopicId)
        XCTAssertEqual(item.dueDate, "2027-03-01")
        XCTAssertEqual(item.scheduledStart, JSON.parseDate("2027-01-05T17:00:00Z"))
        XCTAssertEqual(item.scheduledEnd!.timeIntervalSince(item.scheduledStart!), 90 * 60)
        XCTAssertEqual(item.checklist, [ChecklistEntry(text: "Fähre buchen")])
        XCTAssertEqual(item.links.first?.url, "https://example.com")
    }

    func testDecodesListsAndOtherResponses() throws {
        let items = try decode(ItemsResponse.self, Fixtures.items)
        XCTAssertEqual(items.items.count, 1)
        let login = try decode(LoginResponse.self, Fixtures.login)
        XCTAssertEqual(login.token, "test-token")
        XCTAssertNil(login.user.outlookConnected)
        let me = try decode(User.self, Fixtures.me)
        XCTAssertEqual(me.outlookConnected, false)
        let households = try decode([HouseholdSummary].self, Fixtures.households)
        XCTAssertEqual(households.first?.role, "owner")
        let comments = try decode([Comment].self, Fixtures.comments)
        XCTAssertEqual(comments.first?.authorName, "Christoph")
    }

    func testDecodesGlassAndComputesFill() throws {
        let glass = try decode(GlassSummary.self, Fixtures.glass)
        XCTAssertEqual(glass.totalMinutes, 7 * 24 * 60)
        XCTAssertEqual(glass.layer(.bigRock)?.scheduledMinutes, 90)
        XCTAssertNil(glass.hint)
        // Wach-Zeit = 2/3 der Woche = 6720 Minuten
        XCTAssertEqual(glass.capacityMinutes, 6720)
        XCTAssertEqual(glass.fillFraction(.bigRock), 90.0 / 6720.0, accuracy: 0.0001)
        XCTAssertEqual(glass.fillFraction(.sand), 0)
    }
}

final class EncodingTests: XCTestCase {
    func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSON.encoder().encode(value)
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    func testPatchOmitsUnsetAndSendsExplicitNull() throws {
        var patch = ItemPatch()
        patch.size = .some(nil) // zurück in die Inbox
        patch.title = "Neu"
        let json = try encode(patch)
        XCTAssertEqual(Set(json.keys), ["size", "title"])
        XCTAssertTrue(json["size"] is NSNull)
        XCTAssertEqual(json["title"] as? String, "Neu")
    }

    func testPatchUsesSnakeCaseKeysAndIsoDates() throws {
        var patch = ItemPatch()
        patch.topicId = .some(urlaubTopicId)
        patch.scheduledStart = .some(JSON.parseDate("2027-01-05T17:00:00Z"))
        patch.isPrivate = true
        let json = try encode(patch)
        XCTAssertEqual(json["topic_id"] as? String, urlaubTopicId.uuidString)
        XCTAssertEqual(json["scheduled_start"] as? String, "2027-01-05T17:00:00.000Z")
        XCTAssertEqual(json["is_private"] as? Bool, true)
    }

    func testNewItemOmitsEmptyFields() throws {
        let json = try encode(NewItem(title: "Idee", size: .sand))
        XCTAssertEqual(Set(json.keys), ["title", "size"])
        XCTAssertEqual(json["size"] as? String, "sand")
    }

    func testPatchAppliesLocally() throws {
        let item = try JSON.decoder().decode(Item.self, from: Data(Fixtures.itemPatched.utf8))
        var patch = ItemPatch()
        patch.size = .some(nil)
        patch.status = .done
        let changed = patch.applied(to: item)
        XCTAssertTrue(changed.isInInbox)
        XCTAssertTrue(changed.isDone)
        XCTAssertEqual(changed.topicId, item.topicId)
        XCTAssertTrue(ItemPatch().isEmpty)
        XCTAssertFalse(patch.isEmpty)
    }
}

final class DateTests: XCTestCase {
    var vienna: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return cal
    }

    func testWeekStartsOnMonday() {
        // Mittwoch, 6. Jänner 2027
        let wednesday = vienna.date(from: DateComponents(year: 2027, month: 1, day: 6, hour: 12))!
        let week = Week.interval(containing: wednesday, calendar: vienna)
        XCTAssertEqual(vienna.component(.weekday, from: week.start), 2) // Montag
        XCTAssertEqual(vienna.component(.day, from: week.start), 4)
        XCTAssertEqual(week.duration, 7 * 24 * 3600)
        XCTAssertEqual(Week.number(of: wednesday, calendar: vienna), 1)
    }

    func testDayStringRoundTrip() {
        let date = DayString.date(from: "2027-03-01", calendar: vienna)!
        XCTAssertEqual(DayString.string(from: date, calendar: vienna), "2027-03-01")
        XCTAssertNil(DayString.date(from: "kein-datum", calendar: vienna))
    }

    func testNextFullHour() {
        let date = vienna.date(from: DateComponents(year: 2027, month: 1, day: 6, hour: 9, minute: 41))!
        let next = nextFullHour(after: date, calendar: vienna)
        XCTAssertEqual(vienna.component(.hour, from: next), 10)
        XCTAssertEqual(vienna.component(.minute, from: next), 0)
    }
}

final class AppStoreTests: XCTestCase {
    struct Env {
        let transport: FakeTransport
        let storage: InMemoryTokenStorage
        let store: AppStore
    }

    @MainActor
    func makeEnv(households: String = Fixtures.households) -> Env {
        let transport = FakeTransport()
        let storage = InMemoryTokenStorage()
        let store = AppStore(
            api: APIClient(baseURL: URL(string: "http://server.test")!, transport: transport),
            tokenStorage: storage
        )
        transport.on("POST", "/auth/dev-login", Fixtures.login)
        transport.on("GET", "/me", Fixtures.me)
        transport.on("GET", "/households", households)
        transport.on("GET", "/households/\(householdId.lowercased)", Fixtures.household)
        transport.on("GET", "/households/\(householdId.lowercased)/items", Fixtures.items)
        return Env(transport: transport, storage: storage, store: store)
    }

    @MainActor
    func loggedInEnv() async -> Env {
        let env = makeEnv()
        await env.store.devLogin(email: "christoph@example.com", displayName: "Christoph")
        return env
    }

    @MainActor
    func testLoginLoadsHouseholdAndItems() async {
        let env = await loggedInEnv()
        let store = env.store
        XCTAssertEqual(store.phase, .ready)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(env.storage.token, "test-token")
        XCTAssertEqual(store.household?.name, "Christoph & Eva")
        XCTAssertEqual(store.items(in: .bigRock).map(\.id), [itemId])
        XCTAssertEqual(store.topic(store.items[itemId]?.topicId)?.name, "Urlaub & Reisen")
        XCTAssertTrue(store.inbox.isEmpty)

        let auth = env.transport.requests.last { $0.url?.path == "/households" }?.value(forHTTPHeaderField: "Authorization")
        XCTAssertEqual(auth, "Bearer test-token")
    }

    @MainActor
    func testWithoutHouseholdAsksToCreateOne() async {
        let env = makeEnv(households: "[]")
        await env.store.devLogin(email: "christoph@example.com", displayName: "Christoph")
        XCTAssertEqual(env.store.phase, .needsHousehold)
    }

    @MainActor
    func testCaptureAddsToInbox() async {
        let env = await loggedInEnv()
        let path = "/households/\(householdId.lowercased)/items"
        let created = Fixtures.itemCreated.replacingOccurrences(of: itemId.lowercased, with: "aaaaaaaa-0000-0000-0000-000000000001")
        env.transport.on("POST", path, status: 201, created)

        let item = await env.store.capture("  Sommerurlaub planen  ")
        XCTAssertNotNil(item)
        XCTAssertEqual(env.store.inbox.map(\.title), ["Sommerurlaub planen"])
        XCTAssertEqual(env.transport.lastBody("POST", path)?["title"] as? String, "Sommerurlaub planen")

        let none = await env.store.capture("   ")
        XCTAssertNil(none)
    }

    @MainActor
    func testMoveSendsPatchAndRollsBackOnError() async {
        let env = await loggedInEnv()
        let path = "/items/\(itemId.lowercased)"
        let item = env.store.items[itemId]!
        env.transport.on("PATCH", path, Fixtures.itemCreated) // Server bestätigt: zurück in der Inbox
        await env.store.move(item, to: nil)
        XCTAssertTrue(env.transport.lastBody("PATCH", path)?["size"] is NSNull)
        XCTAssertTrue(env.store.items[itemId]!.isInInbox)

        // Fehlerfall: lokale Änderung wird zurückgenommen
        env.transport.on("PATCH", path, status: 500, #"{"error":"Interner Fehler"}"#)
        let current = env.store.items[itemId]!
        await env.store.move(current, to: .sand)
        XCTAssertTrue(env.store.items[itemId]!.isInInbox)
        XCTAssertEqual(env.store.errorMessage, "Interner Fehler")
    }

    @MainActor
    func testDeltaSyncRemovesDeletedItems() async {
        let env = await loggedInEnv()
        XCTAssertNotNil(env.store.items[itemId])
        let deleted = Fixtures.items.replacingOccurrences(
            of: #""deleted_at":null"#, with: #""deleted_at":"2026-12-06T14:00:00.000Z""#
        )
        env.transport.on("GET", "/households/\(householdId.lowercased)/items", deleted)
        await env.store.sync()
        XCTAssertNil(env.store.items[itemId])

        let query = env.transport.requests.last { $0.url?.path.hasSuffix("/items") == true }?.url?.query ?? ""
        XCTAssertTrue(query.contains("updated_since="), "zweiter Abgleich soll nur Änderungen holen: \(query)")
    }

    @MainActor
    func testExpiredLoginLogsOut() async {
        let env = await loggedInEnv()
        env.transport.on("GET", "/households/\(householdId.lowercased)/items", status: 401, #"{"error":"Nicht angemeldet"}"#)
        await env.store.sync()
        XCTAssertEqual(env.store.phase, .loggedOut)
        XCTAssertNil(env.storage.token)
        XCTAssertTrue(env.store.items.isEmpty)
    }
}
