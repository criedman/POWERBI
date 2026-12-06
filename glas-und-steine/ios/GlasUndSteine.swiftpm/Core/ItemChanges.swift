import Foundation

/// Felder für einen neuen Eintrag. Nur `title` ist Pflicht.
public struct NewItem: Encodable, Sendable {
    public var title: String
    public var notes: String?
    public var size: ItemSize?
    public var topicId: UUID?
    public var circleId: UUID?
    public var isPrivate: Bool?

    public init(
        title: String,
        notes: String? = nil,
        size: ItemSize? = nil,
        topicId: UUID? = nil,
        circleId: UUID? = nil,
        isPrivate: Bool? = nil
    ) {
        self.title = title
        self.notes = notes
        self.size = size
        self.topicId = topicId
        self.circleId = circleId
        self.isPrivate = isPrivate
    }
}

/// Teil-Update eines Eintrags.
///
/// Jedes Feld ist doppelt optional: `nil` = nicht mitschicken, `.some(nil)` = explizit leeren
/// (z. B. `size: .some(nil)` legt einen Eintrag zurück in die Inbox).
public struct ItemPatch: Encodable, Sendable, Equatable {
    public var title: String?
    public var notes: String?
    public var size: ItemSize??
    public var status: ItemStatus?
    public var topicId: UUID??
    public var circleId: UUID??
    public var assigneeId: UUID??
    public var isPrivate: Bool?
    public var dueDate: String??
    public var scheduledStart: Date??
    public var scheduledEnd: Date??
    public var checklist: [ChecklistEntry]?
    public var links: [LinkEntry]?
    public var sortOrder: Double?

    public init() {}

    public var isEmpty: Bool { self == ItemPatch() }

    enum CodingKeys: String, CodingKey {
        case title, notes, size, status, checklist, links
        case topicId = "topic_id"
        case circleId = "circle_id"
        case assigneeId = "assignee_id"
        case isPrivate = "is_private"
        case dueDate = "due_date"
        case scheduledStart = "scheduled_start"
        case scheduledEnd = "scheduled_end"
        case sortOrder = "sort_order"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(title, forKey: .title)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeNullable(size, forKey: .size)
        try c.encodeIfPresent(status, forKey: .status)
        try c.encodeNullable(topicId, forKey: .topicId)
        try c.encodeNullable(circleId, forKey: .circleId)
        try c.encodeNullable(assigneeId, forKey: .assigneeId)
        try c.encodeIfPresent(isPrivate, forKey: .isPrivate)
        try c.encodeNullable(dueDate, forKey: .dueDate)
        try c.encodeNullable(scheduledStart, forKey: .scheduledStart)
        try c.encodeNullable(scheduledEnd, forKey: .scheduledEnd)
        try c.encodeIfPresent(checklist, forKey: .checklist)
        try c.encodeIfPresent(links, forKey: .links)
        try c.encodeIfPresent(sortOrder, forKey: .sortOrder)
    }

    /// Wendet den Patch lokal an (für optimistische Updates in der UI).
    public func applied(to item: Item) -> Item {
        var i = item
        if let title { i.title = title }
        if let notes { i.notes = notes }
        if let size { i.size = size }
        if let status { i.status = status }
        if let topicId { i.topicId = topicId }
        if let circleId { i.circleId = circleId }
        if let assigneeId { i.assigneeId = assigneeId }
        if let isPrivate { i.isPrivate = isPrivate }
        if let dueDate { i.dueDate = dueDate }
        if let scheduledStart { i.scheduledStart = scheduledStart }
        if let scheduledEnd { i.scheduledEnd = scheduledEnd }
        if let checklist { i.checklist = checklist }
        if let links { i.links = links }
        if let sortOrder { i.sortOrder = sortOrder }
        return i
    }
}

extension KeyedEncodingContainer {
    mutating func encodeNullable<T: Encodable>(_ value: T??, forKey key: Key) throws {
        switch value {
        case .none: break
        case .some(.none): try encodeNil(forKey: key)
        case .some(.some(let v)): try encode(v, forKey: key)
        }
    }
}
