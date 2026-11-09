import AppKit
import BoxesKit
import Observation
import SwiftUI

/// Where the cursor should land next.
enum EditorField {
    case room, contents
}

struct FocusRequest: Equatable {
    var box: Box.ID
    var field: EditorField
}

/// Pack is for writing labels; Find is for looking up what's where.
enum AppMode: String, CaseIterable {
    case pack, find

    var title: String {
        switch self {
        case .pack: "Pack"
        case .find: "Find"
        }
    }

    var symbol: String {
        switch self {
        case .pack: "shippingbox"
        case .find: "magnifyingglass"
        }
    }
}

@Observable
final class AppModel {
    let store: BoxStore
    var selection: Box.ID?
    /// Remembered, so after the move Boxes opens straight to Find.
    var mode: AppMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode") }
    }

    /// What Find is looking for.
    var query = "" {
        didSet {
            // A new search looks in every room; pick one afterwards to narrow it.
            if oldValue.isEmpty, !query.isEmpty { roomScope = nil }
        }
    }
    /// Find narrowed to one room (a `RoomGroup.id`); nil shows every room.
    var roomScope: String?
    /// Set to put the cursor in Find's search field.
    var isSearchFocused = false

    /// Set to move the cursor; that box's label picks it up and clears it.
    var pendingFocus: FocusRequest?
    /// The box whose label just came out of the printer, so the next step is obvious.
    var justPrinted: Box.ID?

    private(set) var printers: [String] = []
    var printerName: String? {
        didSet { UserDefaults.standard.set(printerName, forKey: "printerName") }
    }
    var isShowingPrinterHelp = false
    /// How many labels come out for each box, say one for the top and one for a side.
    /// Set once and remembered for every label after.
    var labelsPerBox: Int {
        didSet { UserDefaults.standard.set(labelsPerBox, forKey: "labelsPerBox") }
    }
    /// The "+ Add Room" chip is open for typing.
    var isAddingRoom = false

    @ObservationIgnored weak var undoManager: UndoManager?

    init(store: BoxStore) {
        self.store = store
        mode = UserDefaults.standard.string(forKey: "mode").flatMap(AppMode.init) ?? .pack
        let saved = UserDefaults.standard.integer(forKey: "labelsPerBox")
        labelsPerBox = LabelPrinting.copiesRange.contains(saved) ? saved : 1
        refreshPrinters()
        if store.boxes.isEmpty {
            store.addBox()
        }
        selection = store.boxes.last?.id
        if let box = selectedBox {
            focus(box.roomName.isEmpty ? .room : .contents, in: box.id)
        }
    }

    func focus(_ field: EditorField, in box: Box.ID) {
        pendingFocus = FocusRequest(box: box, field: field)
    }

    var selectedBox: Box? {
        store[selection]
    }

    /// The Pack list: newest first.
    var visibleBoxes: [Box] {
        store.boxes.reversed()
    }

    // MARK: Boxes

    /// Starts the next box in the same room, since you pack a room at a time.
    /// If the newest box is still waiting to be filled, it goes there instead of making another.
    func newBox() {
        mode = .pack
        if let newest = emptyNewestBox {
            selection = newest.id
            focus(newest.roomName.isEmpty ? .room : .contents, in: newest.id)
            return
        }
        let room = nextRoom
        let box = store.addBox(room: room)
        withAnimation(.snappy(duration: 0.35)) {
            selection = box.id
        }
        focus(room.isEmpty ? .room : .contents, in: box.id)
    }

    /// Where New Box will land: its number and room.
    var upcomingBox: (number: Int, room: String) {
        if let newest = emptyNewestBox {
            return (newest.number, newest.roomName)
        }
        return (store.nextNumber, nextRoom)
    }

    private var emptyNewestBox: Box? {
        guard let newest = store.boxes.last, newest.items.isEmpty, !newest.isPrinted else { return nil }
        return newest
    }

    private var nextRoom: String {
        selectedBox?.roomName ?? store.boxes.last?.roomName ?? ""
    }

    /// Opens a box's label in Pack, say after finding it.
    func edit(_ id: Box.ID) {
        selection = id
        mode = .pack
    }

    /// ⌘F: over to Find, cursor in the search field.
    func find() {
        mode = .find
        isSearchFocused = true
    }

    // MARK: Rooms

    /// Puts a room on a box. With nothing listed yet, the cursor moves on to the contents.
    func setRoom(_ room: String, for id: Box.ID) {
        guard var box = store[id] else { return }
        box.room = room
        store.update(box)
        if box.items.isEmpty {
            focus(.contents, in: id)
        }
    }

    func addRoom(_ name: String, to id: Box.ID) {
        let room = store.addRoom(name)
        if !room.isEmpty {
            setRoom(room, for: id)
        }
    }

    func delete(_ id: Box.ID) {
        let visible = visibleBoxes
        guard let box = store.remove(id) else { return }
        if selection == id {
            let index = visible.firstIndex { $0.id == id } ?? 0
            let remaining = visible.filter { $0.id != id }
            selection = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
        }
        undoManager?.registerUndo(withTarget: self) { model in
            model.store.restore(box)
            model.selection = box.id
        }
        undoManager?.setActionName("Delete Box \(box.number)")
    }

    func deleteSelected() {
        if let selection { delete(selection) }
    }

    // MARK: Printing

    var labelPrinterIsReady: Bool {
        printerName.map(printers.contains) ?? false
    }

    func refreshPrinters() {
        printers = LabelPrinting.printerNames
        let saved = UserDefaults.standard.string(forKey: "printerName")
        if let saved, printers.contains(saved) {
            printerName = saved
        } else if printerName == nil || !printers.contains(printerName!) {
            printerName = LabelPrinting.likelyLabelPrinter(in: printers)
        }
    }

    func printSelected(showingPanel: Bool = false) {
        guard let box = selectedBox else { return }
        if print([box], showingPanel: showingPanel) {
            // A small tap on the trackpad, like the label landing in your hand.
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            withAnimation(.snappy) { justPrinted = box.id }
        }
    }

    func printUnprinted() {
        guard !store.unprinted.isEmpty else { return NSSound.beep() }
        print(store.unprinted, showingPanel: false)
    }

    @discardableResult
    private func print(_ boxes: [Box], showingPanel: Bool) -> Bool {
        guard !boxes.isEmpty else { return false }
        // With no label printer to send it to, let the person choose rather than guess.
        let needsPanel = showingPanel || !labelPrinterIsReady
        let printed = LabelPrinting.print(boxes, copies: labelsPerBox, on: printerName, showingPanel: needsPanel)
        if printed {
            store.markPrinted(boxes.map(\.id))
            // A room that's made it onto a label is worth a button.
            boxes.forEach { store.addRoom($0.roomName) }
        }
        return printed
    }
}
