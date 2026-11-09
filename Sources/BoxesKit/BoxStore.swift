import Foundation
import Observation

/// One room's boxes, for finding things.
public nonisolated struct RoomGroup: Identifiable, Equatable, Sendable {
    /// As it's written on the labels; empty for boxes with no room yet.
    public var room: String
    public var boxes: [Box]

    public var id: String { room.lowercased() }
}

/// Every box in the move, saved to disk as you type.
@Observable
public final class BoxStore {
    /// Lowest number first.
    public private(set) var boxes: [Box] = []
    /// Rooms you've named yourself, like "Laundry Room", in the order you added them.
    public private(set) var customRooms: [String] = []

    public static let commonRooms = ["Kitchen", "Living Room", "Bedroom", "Bathroom", "Office", "Garage"]

    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    /// Pass `nil` to keep everything in memory.
    public init(fileURL: URL?) {
        self.fileURL = fileURL
        load()
    }

    public static var defaultFileURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Boxes", directoryHint: .isDirectory)
            .appending(path: "boxes.json")
    }

    public subscript(id: Box.ID?) -> Box? {
        guard let id else { return nil }
        return boxes.first { $0.id == id }
    }

    public var nextNumber: Int {
        (boxes.map(\.number).max() ?? 0) + 1
    }

    /// Boxes with something written on them whose label hasn't been printed.
    public var unprinted: [Box] {
        boxes.filter { !$0.isPrinted && !$0.isBlank }
    }

    // MARK: Changes

    @discardableResult
    public func addBox(room: String = "") -> Box {
        let box = Box(number: nextNumber, room: room)
        boxes.append(box)
        scheduleSave()
        return box
    }

    /// Saves edits to a box. Changing anything that shows on the label means it needs printing again.
    public func update(_ box: Box) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        var box = box
        if box.isPrinted, !box.printsSameLabel(as: boxes[index]) {
            box.isPrinted = false
        }
        guard box != boxes[index] else { return }
        boxes[index] = box
        scheduleSave()
    }

    public func markPrinted(_ ids: some Sequence<Box.ID>) {
        let ids = Set(ids)
        for index in boxes.indices where ids.contains(boxes[index].id) {
            boxes[index].isPrinted = true
        }
        scheduleSave()
    }

    /// Removes a box and hands it back, so it can be restored.
    @discardableResult
    public func remove(_ id: Box.ID) -> Box? {
        guard let index = boxes.firstIndex(where: { $0.id == id }) else { return nil }
        let box = boxes.remove(at: index)
        scheduleSave()
        return box
    }

    /// Puts a removed box back. If its number was handed out again in the meantime,
    /// it gets the next free one and will need a fresh label.
    public func restore(_ box: Box) {
        var box = box
        if boxes.contains(where: { $0.number == box.number }) {
            box.number = nextNumber
            box.isPrinted = false
        }
        let index = boxes.firstIndex { $0.number > box.number } ?? boxes.endIndex
        boxes.insert(box, at: index)
        scheduleSave()
    }

    // MARK: Rooms

    /// One-click room choices, in an order that doesn't jump around: the common
    /// rooms, then your own in the order you added them. Common rooms you
    /// haven't used step aside once the list gets long.
    public func suggestedRooms(excluding id: Box.ID? = nil) -> [String] {
        var seen = Set(Self.commonRooms.map { $0.lowercased() })
        var custom: [String] = []
        // Rooms only ever typed on a box (never added) still count, after the added ones.
        let typed = boxes.filter { $0.id != id }.map(\.roomName)
        for room in customRooms + typed where !room.isEmpty && seen.insert(room.lowercased()).inserted {
            custom.append(room)
        }

        let used = Set(boxes.map { $0.roomName.lowercased() })
        var common = Self.commonRooms
        while common.count + custom.count > Self.roomLimit,
              let unused = common.lastIndex(where: { !used.contains($0.lowercased()) }) {
            common.remove(at: unused)
        }
        return common + custom
    }

    /// Past this many, unused common rooms make way for yours.
    static let roomLimit = 8

    /// Remembers a room so it's one click next time, and returns how it's spelled.
    @discardableResult
    public func addRoom(_ name: String) -> String {
        let room = tidyRoom(name)
        let known = Self.commonRooms + customRooms
        if !room.isEmpty, !known.contains(where: { $0.caseInsensitiveCompare(room) == .orderedSame }) {
            customRooms.append(room)
            scheduleSave()
        }
        return room
    }

    /// A room you added that no other box is using can be taken off the list,
    /// say if it was a typo.
    public func canRemoveRoom(_ room: String, excluding id: Box.ID? = nil) -> Bool {
        customRooms.contains(room)
            && !boxes.contains { $0.id != id && $0.roomName.caseInsensitiveCompare(room) == .orderedSame }
    }

    public func removeRoom(_ room: String) {
        customRooms.removeAll { $0.caseInsensitiveCompare(room) == .orderedSame }
        scheduleSave()
    }

    /// Cleans up a typed room so the same room is always spelled the same way:
    /// "kitchen" becomes "Kitchen", and "  living   room " becomes "Living Room".
    public func tidyRoom(_ room: String, excluding id: Box.ID? = nil) -> String {
        let words = room.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return "" }
        let tidy = words.joined(separator: " ")
        if let known = suggestedRooms(excluding: id).first(where: { $0.caseInsensitiveCompare(tidy) == .orderedSame }) {
            return known
        }
        return tidy == tidy.lowercased() ? tidy.capitalized : tidy
    }

    // MARK: Search

    /// Boxes matching every word of the query, by number, room or contents.
    public func search(_ query: String) -> [Box] {
        let words = Self.searchWords(query)
        guard !words.isEmpty else { return boxes }
        return boxes.filter { box in
            words.allSatisfy { word in
                String(box.number) == word
                    || box.roomName.localizedStandardContains(word)
                    || box.items.contains { $0.localizedStandardContains(word) }
            }
        }
    }

    /// The lines of a box that a search hit, so a result can say *why* it matched.
    public static func matchingItems(in box: Box, for query: String) -> [String] {
        let words = searchWords(query)
        guard !words.isEmpty else { return [] }
        return box.items.filter { item in words.contains { item.localizedStandardContains($0) } }
    }

    /// The words a search looks for: "box #12 mugs" looks for "12" and "mugs".
    public static func searchWords(_ query: String) -> [String] {
        query
            .split(whereSeparator: { $0.isWhitespace || $0 == "#" })
            .map(String.init)
            .filter { $0.caseInsensitiveCompare("box") != .orderedSame }
    }

    /// Boxes with something on them, grouped by room for looking things up:
    /// rooms A to Z, then boxes with no room yet, each room's boxes in number order.
    public func roomGroups(matching query: String = "") -> [RoomGroup] {
        // A room is always spelled the way its first box has it, whatever the search finds.
        var spelling: [String: String] = [:]
        for box in boxes where !box.isBlank && spelling[box.roomName.lowercased()] == nil {
            spelling[box.roomName.lowercased()] = box.roomName
        }
        var groups: [String: RoomGroup] = [:]
        for box in search(query) where !box.isBlank {
            let key = box.roomName.lowercased()
            groups[key, default: RoomGroup(room: spelling[key] ?? box.roomName, boxes: [])].boxes.append(box)
        }
        return groups.values.sorted { a, b in
            if a.room.isEmpty != b.room.isEmpty { return b.room.isEmpty }
            return a.room.localizedStandardCompare(b.room) == .orderedAscending
        }
    }

    // MARK: Saving

    private struct Archive: Codable {
        var version = 1
        var boxes: [Box]
        /// Missing in files saved before custom rooms existed.
        var rooms: [String]?
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let archive = try decoder.decode(Archive.self, from: data)
            boxes = archive.boxes.sorted { $0.number < $1.number }
            customRooms = archive.rooms ?? []
        } catch {
            // Never write over a file we couldn't read; set it aside instead.
            let stamp = Int(Date.now.timeIntervalSince1970)
            let aside = fileURL.deletingLastPathComponent().appending(path: "boxes-unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: fileURL, to: aside)
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    public func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        guard let fileURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(Archive(boxes: boxes, rooms: customRooms)).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Boxes: couldn't save — \(error.localizedDescription)")
        }
    }
}
