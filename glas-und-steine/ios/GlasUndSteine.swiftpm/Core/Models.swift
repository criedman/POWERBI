import Foundation

// Datenmodelle – spiegeln die JSON-Antworten des Backends (snake_case → camelCase).

public enum ItemSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case bigRock = "big_rock"
    case pebble
    case sand

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .bigRock: "Große Steine"
        case .pebble: "Kleine Steine"
        case .sand: "Sand"
        }
    }

    public var singular: String {
        switch self {
        case .bigRock: "Großer Stein"
        case .pebble: "Kleiner Stein"
        case .sand: "Sand"
        }
    }

    /// SF-Symbol
    public var symbol: String {
        switch self {
        case .bigRock: "mountain.2.fill"
        case .pebble: "circle.grid.2x2.fill"
        case .sand: "aqi.medium"
        }
    }

    public var explanation: String {
        switch self {
        case .bigRock: "Das Wichtigste – kommt zuerst ins Glas."
        case .pebble: "Wichtig, aber flexibel."
        case .sand: "Kleinkram – füllt die Lücken."
        }
    }
}

public enum ItemStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case idea
    case planned
    case inProgress = "in_progress"
    case done

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .idea: "Idee"
        case .planned: "Geplant"
        case .inProgress: "In Arbeit"
        case .done: "Erledigt"
        }
    }

    public var symbol: String {
        switch self {
        case .idea: "lightbulb"
        case .planned: "calendar"
        case .inProgress: "hammer"
        case .done: "checkmark.circle.fill"
        }
    }
}

public struct ChecklistEntry: Codable, Hashable, Sendable {
    public var text: String
    public var done: Bool

    public init(text: String, done: Bool = false) {
        self.text = text
        self.done = done
    }
}

public struct LinkEntry: Codable, Hashable, Sendable {
    public var title: String
    public var url: String

    public init(title: String, url: String) {
        self.title = title
        self.url = url
    }
}

public struct Item: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let createdBy: UUID
    public var assigneeId: UUID?
    public var title: String
    public var notes: String
    public var size: ItemSize?
    public var status: ItemStatus
    public var topicId: UUID?
    public var circleId: UUID?
    public var isPrivate: Bool
    /// "YYYY-MM-DD"
    public var dueDate: String?
    public var scheduledStart: Date?
    public var scheduledEnd: Date?
    public var checklist: [ChecklistEntry]
    public var links: [LinkEntry]
    public var sortOrder: Double
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public var isInInbox: Bool { size == nil }
    public var isDone: Bool { status == .done }
}

public struct Topic: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var icon: String?
    public var color: String?
    public var sortOrder: Int
}

public struct PeopleCircle: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var icon: String?
    public var sortOrder: Int
}

public struct Member: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var displayName: String
    public var email: String
    public var role: String
}

public struct HouseholdSummary: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var role: String?
}

public struct HouseholdDetail: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var inviteCode: String
    public var members: [Member]
    public var topics: [Topic]
    public var circles: [PeopleCircle]
}

public struct User: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var email: String
    public var displayName: String
    public var outlookConnected: Bool?
}

public struct LoginResponse: Codable, Sendable {
    public let token: String
    public let user: User
}

public struct ItemsResponse: Codable, Sendable {
    public let items: [Item]
    public let serverTime: Date
}

public struct Comment: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var body: String
    public var createdAt: Date
    public var authorId: UUID
    public var authorName: String?
}

public struct GlassLayer: Codable, Hashable, Sendable {
    public let size: ItemSize
    public let scheduledCount: Int
    public let scheduledMinutes: Int
    public let unscheduledOpen: Int
}

public struct GlassSummary: Codable, Hashable, Sendable {
    public let from: Date
    public let to: Date
    public let totalMinutes: Int
    public let layers: [GlassLayer]
    public let inboxCount: Int
    public let hint: String?

    public func layer(_ size: ItemSize) -> GlassLayer? {
        layers.first { $0.size == size }
    }

    /// Wach-Zeit im Zeitraum (16 von 24 Stunden) – das ist „das Glas“.
    public var capacityMinutes: Int { totalMinutes * 2 / 3 }

    /// Füllstand je Schicht (0…1), von unten nach oben: große Steine, kleine Steine, Sand.
    public func fillFraction(_ size: ItemSize) -> Double {
        guard capacityMinutes > 0, let layer = layer(size) else { return 0 }
        return min(1, Double(layer.scheduledMinutes) / Double(capacityMinutes))
    }
}

public struct CalendarEvent: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public var subject: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var webLink: String?
}

public struct CalendarEventResult: Codable, Sendable {
    public struct EventRef: Codable, Sendable {
        public let id: String
        public let webLink: String?
        public let created: Bool
    }

    public let item: Item
    public let event: EventRef
}
