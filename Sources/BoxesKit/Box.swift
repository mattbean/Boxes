import Foundation

/// One packed box. Its number is handed out once and never changes, so the
/// sticker on the cardboard always matches the app.
public nonisolated struct Box: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var number: Int
    public var room: String
    /// Free text, one thing per line.
    public var contents: String
    public var fragile: Bool
    public var heavy: Bool
    /// True while the label on the box still matches what's written here.
    public var isPrinted: Bool
    public var created: Date

    public init(
        id: UUID = UUID(),
        number: Int,
        room: String = "",
        contents: String = "",
        fragile: Bool = false,
        heavy: Bool = false,
        isPrinted: Bool = false,
        // Whole seconds, so it saves and loads exactly.
        created: Date = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
    ) {
        self.id = id
        self.number = number
        self.room = room
        self.contents = contents
        self.fragile = fragile
        self.heavy = heavy
        self.isPrinted = isPrinted
        self.created = created
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        number = try values.decode(Int.self, forKey: .number)
        room = try values.decode(String.self, forKey: .room)
        contents = try values.decode(String.self, forKey: .contents)
        fragile = try values.decode(Bool.self, forKey: .fragile)
        // Missing in files saved before Heavy existed.
        heavy = try values.decodeIfPresent(Bool.self, forKey: .heavy) ?? false
        isPrinted = try values.decode(Bool.self, forKey: .isPrinted)
        created = try values.decode(Date.self, forKey: .created)
    }

    /// Contents, one entry per non-blank line.
    public var items: [String] {
        contents
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public var roomName: String {
        room.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The warnings along the bottom of the label, in the order they print.
    public var handling: [Handling] {
        (fragile ? [.fragile] : []) + (heavy ? [.heavy] : [])
    }

    /// Nothing written on it yet.
    public var isBlank: Bool {
        roomName.isEmpty && items.isEmpty && handling.isEmpty
    }

    /// Whether two versions of a box would come out of the printer looking the same.
    public func printsSameLabel(as other: Box) -> Bool {
        number == other.number && roomName == other.roomName && items == other.items && handling == other.handling
    }
}

/// A warning printed in the band along the bottom of a label.
public nonisolated enum Handling: CaseIterable, Hashable, Sendable {
    case fragile, heavy

    public var title: String {
        switch self {
        case .fragile: "Fragile"
        case .heavy: "Heavy"
        }
    }

    public var symbol: String {
        switch self {
        case .fragile: "wineglass.fill"
        case .heavy: "scalemass.fill"
        }
    }

    /// The small print beside the word, when it has the band to itself.
    public var note: String {
        switch self {
        case .fragile: "HANDLE WITH CARE"
        case .heavy: "LIFT WITH CARE"
        }
    }
}
