import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum APIError: Error, LocalizedError, Equatable {
    case notAuthenticated
    case http(status: Int, message: String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .notAuthenticated: "Bitte melde dich an."
        case .http(_, let message): message
        case .invalidResponse: "Der Server hat unerwartet geantwortet."
        }
    }
}

/// Abstraktion über das Netzwerk, damit Tests ohne Server laufen.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http)
    }
}

enum JSON {
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let date = parseDate(s) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Ungültiges Datum: \(s)")
        }
        return d
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(formatDate(date))
        }
        return e
    }

    static func parseDate(_ s: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: s) { return d }
        return ISO8601DateFormatter().date(from: s)
    }

    static func formatDate(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }
}

/// Client für die REST-API des Backends.
public final class APIClient: @unchecked Sendable {
    public let baseURL: URL
    public var token: String?
    private let transport: HTTPTransport

    public init(baseURL: URL, token: String? = nil, transport: HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.token = token
        self.transport = transport
    }

    // MARK: Auth

    public func devLogin(email: String, displayName: String) async throws -> LoginResponse {
        struct Body: Encodable { let email: String; let displayName: String }
        return try await request("POST", "/auth/dev-login", body: Body(email: email, displayName: displayName), auth: false)
    }

    public func me() async throws -> User {
        try await request("GET", "/me")
    }

    // MARK: Haushalt

    public func households() async throws -> [HouseholdSummary] {
        try await request("GET", "/households")
    }

    public func createHousehold(name: String) async throws -> HouseholdSummary {
        struct Body: Encodable { let name: String }
        return try await request("POST", "/households", body: Body(name: name))
    }

    public func joinHousehold(inviteCode: String) async throws -> HouseholdSummary {
        struct Body: Encodable { let inviteCode: String }
        return try await request("POST", "/households/join", body: Body(inviteCode: inviteCode))
    }

    public func household(_ id: UUID) async throws -> HouseholdDetail {
        try await request("GET", "/households/\(id.lowercased)")
    }

    public func createTopic(householdId: UUID, name: String, icon: String?, color: String?) async throws -> Topic {
        struct Body: Encodable { let name: String; let icon: String?; let color: String? }
        return try await request("POST", "/households/\(householdId.lowercased)/topics", body: Body(name: name, icon: icon, color: color))
    }

    public func createCircle(householdId: UUID, name: String, icon: String?) async throws -> PeopleCircle {
        struct Body: Encodable { let name: String; let icon: String? }
        return try await request("POST", "/households/\(householdId.lowercased)/circles", body: Body(name: name, icon: icon))
    }

    // MARK: Einträge

    /// Ohne `updatedSince`: alle aktiven Einträge. Mit: nur Änderungen (inkl. gelöschter) seit dem Zeitpunkt.
    public func items(householdId: UUID, updatedSince: Date? = nil) async throws -> ItemsResponse {
        var query: [URLQueryItem] = []
        if let updatedSince { query.append(URLQueryItem(name: "updated_since", value: JSON.formatDate(updatedSince))) }
        return try await request("GET", "/households/\(householdId.lowercased)/items", query: query)
    }

    public func createItem(householdId: UUID, _ item: NewItem) async throws -> Item {
        try await request("POST", "/households/\(householdId.lowercased)/items", body: item)
    }

    public func updateItem(_ id: UUID, _ patch: ItemPatch) async throws -> Item {
        try await request("PATCH", "/items/\(id.lowercased)", body: patch)
    }

    public func deleteItem(_ id: UUID) async throws {
        let _: Empty = try await request("DELETE", "/items/\(id.lowercased)")
    }

    public func comments(itemId: UUID) async throws -> [Comment] {
        try await request("GET", "/items/\(itemId.lowercased)/comments")
    }

    public func addComment(itemId: UUID, body text: String) async throws -> Comment {
        struct Body: Encodable { let body: String }
        return try await request("POST", "/items/\(itemId.lowercased)/comments", body: Body(body: text))
    }

    // MARK: Glas & Kalender

    public func glass(householdId: UUID, from: Date, to: Date) async throws -> GlassSummary {
        try await request("GET", "/households/\(householdId.lowercased)/glass", query: range(from, to))
    }

    public func calendarEvents(from: Date, to: Date) async throws -> [CalendarEvent] {
        try await request("GET", "/calendar/events", query: range(from, to))
    }

    public func outlookConnectURL() async throws -> URL {
        struct Response: Decodable { let authorizeUrl: URL }
        let r: Response = try await request("GET", "/calendar/microsoft/connect")
        return r.authorizeUrl
    }

    public func disconnectOutlook() async throws {
        let _: Empty = try await request("DELETE", "/calendar/microsoft")
    }

    public func createCalendarEvent(itemId: UUID, start: Date, end: Date, inviteHousehold: Bool) async throws -> CalendarEventResult {
        struct Body: Encodable { let start: Date; let end: Date; let inviteHousehold: Bool }
        return try await request(
            "POST", "/items/\(itemId.lowercased)/calendar-event",
            body: Body(start: start, end: end, inviteHousehold: inviteHousehold)
        )
    }

    /// .ics-Datei als Fallback ohne Outlook-Konto.
    public func icsData(itemId: UUID, start: Date? = nil, end: Date? = nil) async throws -> Data {
        var query: [URLQueryItem] = []
        if let start { query.append(URLQueryItem(name: "start", value: JSON.formatDate(start))) }
        if let end { query.append(URLQueryItem(name: "end", value: JSON.formatDate(end))) }
        return try await raw("GET", "/items/\(itemId.lowercased)/ics", query: query, body: Optional<Empty>.none, auth: true)
    }

    // MARK: Intern

    private struct Empty: Codable {}

    private func range(_ from: Date, _ to: Date) -> [URLQueryItem] {
        [URLQueryItem(name: "from", value: JSON.formatDate(from)), URLQueryItem(name: "to", value: JSON.formatDate(to))]
    }

    private func request<T: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], auth: Bool = true) async throws -> T {
        try await request(method, path, query: query, body: Optional<Empty>.none, auth: auth)
    }

    private func request<T: Decodable, B: Encodable>(
        _ method: String, _ path: String, query: [URLQueryItem] = [], body: B?, auth: Bool = true
    ) async throws -> T {
        let data = try await raw(method, path, query: query, body: body, auth: auth)
        if T.self == Empty.self { return Empty() as! T }
        return try JSON.decoder().decode(T.self, from: data)
    }

    private func raw<B: Encodable>(_ method: String, _ path: String, query: [URLQueryItem], body: B?, auth: Bool) async throws -> Data {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var req = URLRequest(url: components.url!)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if auth {
            guard let token else { throw APIError.notAuthenticated }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSON.encoder().encode(body)
        }

        let (data, response) = try await transport.send(req)
        switch response.statusCode {
        case 200..<300:
            return data
        case 401:
            throw APIError.notAuthenticated
        default:
            struct ErrorBody: Decodable { let error: String }
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
                ?? "Fehler \(response.statusCode)"
            throw APIError.http(status: response.statusCode, message: message)
        }
    }
}

extension UUID {
    /// Das Backend erwartet UUIDs in Kleinbuchstaben.
    var lowercased: String { uuidString.lowercased() }
}
