import Foundation
@testable import BoxesKit

let storeChecks: [Check] = [
    ("box numbers count up and never repeat", {
        let store = BoxStore(fileURL: nil)
        let first = store.addBox(room: "Kitchen")
        let second = store.addBox()
        expect(first.number == 1 && second.number == 2)
        store.remove(first.id)
        expect(store.addBox().number == 3)
    }),

    ("editing a printed box means it needs a new label", {
        let store = BoxStore(fileURL: nil)
        var box = store.addBox(room: "Kitchen")
        box.contents = "Blender"
        store.update(box)
        store.markPrinted([box.id])
        expect(store[box.id]?.isPrinted == true)

        // Changes that don't show on the label keep it printed.
        var same = try require(store[box.id])
        same.contents = "Blender\n\n"
        store.update(same)
        expect(store[box.id]?.isPrinted == true)

        var changed = try require(store[box.id])
        changed.contents = "Blender\nToaster"
        store.update(changed)
        expect(store[box.id]?.isPrinted == false)

        store.markPrinted([box.id])
        var heavy = try require(store[box.id])
        heavy.heavy = true
        store.update(heavy)
        expect(store[box.id]?.isPrinted == false, "marking it heavy needs a new label")
    }),

    ("blank boxes aren't waiting to print", {
        let store = BoxStore(fileURL: nil)
        store.addBox()
        expect(store.unprinted.isEmpty)
        expect(!Box(number: 9, heavy: true).isBlank, "a box marked heavy has something on it")
        var box = store.addBox()
        box.room = "Office"
        store.update(box)
        expect(store.unprinted.map(\.number) == [2])
    }),

    ("rooms are tidied to match ones already in use", {
        let store = BoxStore(fileURL: nil)
        var box = store.addBox()
        box.room = "Kid's Room"
        store.update(box)
        expect(store.tidyRoom("  kid's   room ") == "Kid's Room")
        expect(store.tidyRoom("living room") == "Living Room")
        expect(store.tidyRoom("TV nook") == "TV nook")
        expect(store.tidyRoom("   ") == "")
    }),

    ("room buttons keep a steady order: common rooms, then yours", {
        let store = BoxStore(fileURL: nil)
        store.addRoom("laundry room")
        var box = store.addBox()
        box.room = "Nursery"   // typed on a box, never added
        store.update(box)
        expect(store.suggestedRooms() == BoxStore.commonRooms + ["Laundry Room", "Nursery"], "\(store.suggestedRooms())")
    }),

    ("unused common rooms step aside once you have lots of your own", {
        let store = BoxStore(fileURL: nil)
        var box = store.addBox()
        box.room = "Garage"
        store.update(box)
        for room in ["Laundry Room", "Nursery", "Attic", "Den"] { store.addRoom(room) }
        let rooms = store.suggestedRooms()
        expect(rooms.count == 8, "\(rooms)")
        expect(rooms.contains("Garage"), "a common room in use stays: \(rooms)")
        expect(!rooms.contains("Office"), "an unused common room makes way: \(rooms)")
        expect(Array(rooms.suffix(4)) == ["Laundry Room", "Nursery", "Attic", "Den"], "\(rooms)")
    }),

    ("added rooms are tidied and never doubled up", {
        let store = BoxStore(fileURL: nil)
        expect(store.addRoom("  laundry   room ") == "Laundry Room")
        expect(store.addRoom("LAUNDRY ROOM") == "Laundry Room")
        expect(store.addRoom("Kid's room") == "Kid's room", "mixed case is kept as typed")
        expect(store.addRoom("kitchen") == "Kitchen")
        expect(store.addRoom("   ") == "")
        expect(store.customRooms == ["Laundry Room", "Kid's room"], "\(store.customRooms)")
    }),

    ("a room you added can be removed unless a box is using it", {
        let store = BoxStore(fileURL: nil)
        store.addRoom("Laundry Room")
        store.addRoom("Atic")
        var box = store.addBox()
        box.room = "Laundry Room"
        store.update(box)
        expect(!store.canRemoveRoom("Laundry Room"))
        expect(store.canRemoveRoom("Laundry Room", excluding: box.id), "the box you're on doesn't count")
        expect(store.canRemoveRoom("Atic"))
        expect(!store.canRemoveRoom("Kitchen"), "common rooms aren't yours to remove")
        store.removeRoom("Atic")
        expect(store.customRooms == ["Laundry Room"], "\(store.customRooms)")
    }),

    ("your rooms survive a restart, and older files still open", {
        let url = FileManager.default.temporaryDirectory.appending(path: "boxes-check-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = BoxStore(fileURL: url)
        store.addRoom("Laundry Room")
        store.addBox(room: "Laundry Room")
        store.saveNow()
        expect(BoxStore(fileURL: url).customRooms == ["Laundry Room"])

        let old = #"{"version":1,"boxes":[{"id":"8A19C414-510A-41D4-B2DC-7C4126E7297E","number":4,"room":"Den","contents":"Lamp","fragile":false,"isPrinted":true,"created":"2026-10-30T00:43:13Z"}]}"#
        try Data(old.utf8).write(to: url)
        let reopened = BoxStore(fileURL: url)
        expect(reopened.boxes.map(\.number) == [4] && reopened.customRooms.isEmpty)
        expect(reopened.boxes.first?.heavy == false, "files from before Heavy open with it off")
        expect(reopened.suggestedRooms().contains("Den"))
    }),

    ("search finds boxes by contents, room or number", {
        let store = BoxStore(fileURL: nil)
        for (room, contents) in [("Kitchen", "Blender\nCoffee maker"), ("Bedroom", "Lamp"), ("Kitchen", "Mugs")] {
            var box = store.addBox()
            box.room = room
            box.contents = contents
            store.update(box)
        }
        expect(store.search("coffee").map(\.number) == [1])
        expect(store.search("KITCHEN").map(\.number) == [1, 3])
        expect(store.search("kitchen mugs").map(\.number) == [3])
        expect(store.search("box 2").map(\.number) == [2])
        expect(store.search("#2").map(\.number) == [2])
        expect(store.search("").count == 3)
        expect(BoxStore.matchingItems(in: store.boxes[0], for: "coffee") == ["Coffee maker"])
    }),

    ("Find groups boxes by room, A to Z, with roomless boxes last", {
        let store = BoxStore(fileURL: nil)
        for (room, contents) in [("Office", "Lamp"), ("", "Mystery cables"), ("Kitchen", "Mugs"), ("office", "Stapler"), ("Den", "")] {
            var box = store.addBox()
            box.room = room
            box.contents = contents
            store.update(box)
        }
        store.addBox()  // blank: nothing to find
        let groups = store.roomGroups()
        expect(groups.map(\.room) == ["Den", "Kitchen", "Office", ""], "\(groups.map(\.room))")
        expect(groups.first { $0.id == "office" }?.boxes.map(\.number) == [1, 4], "spelled differently, same room")
        expect(groups.flatMap(\.boxes).count == 5, "the blank box is left out")

        let found = store.roomGroups(matching: "stapler")
        expect(found.map(\.room) == ["Office"] && found[0].boxes.map(\.number) == [4], "\(found)")
        expect(store.roomGroups(matching: "nothing like this").isEmpty)
    }),

    ("restoring after the number was reused gets a new number", {
        let store = BoxStore(fileURL: nil)
        store.addBox()
        let second = store.addBox()
        let removed = try require(store.remove(second.id))
        store.addBox()  // takes number 2 again
        store.restore(removed)
        expect(store.boxes.map(\.number) == [1, 2, 3], "\(store.boxes.map(\.number))")
    }),

    ("saves and loads", {
        let url = FileManager.default.temporaryDirectory.appending(path: "boxes-check-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = BoxStore(fileURL: url)
        var box = store.addBox()
        box.room = "Garage"
        box.contents = "Drill\nLadder"
        box.fragile = true
        box.heavy = true
        store.update(box)
        store.markPrinted([box.id])
        store.saveNow()
        expect(BoxStore(fileURL: url).boxes == store.boxes)
    }),

    ("an unreadable file is set aside, never overwritten", {
        let folder = FileManager.default.temporaryDirectory.appending(path: "boxes-check-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "boxes.json")
        try Data("not json".utf8).write(to: url)
        let store = BoxStore(fileURL: url)
        expect(store.boxes.isEmpty)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path())
        expect(names.contains { $0.hasPrefix("boxes-unreadable-") }, "\(names)")
    }),
]
