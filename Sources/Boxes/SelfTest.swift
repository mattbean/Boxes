#if DEBUG
import AppKit
import BoxesKit
import SwiftUI

/// Drives the real window the way a person would — typing, pressing Return and
/// Tab, using menu shortcuts — checking the result and saving a snapshot after
/// each step. Debug builds only:
///
///     Boxes -selfTest <output folder> -dataPath <scratch file> -selfTestPrinter <queue>
enum SelfTest {
    static func startIfRequested() {
        guard let folder = UserDefaults.standard.string(forKey: "selfTest") else { return }
        Task { await Runner(folder: URL(filePath: folder)).run() }
    }
}

private final class Runner {
    let folder: URL
    var log: [String] = []
    var failures = 0

    init(folder: URL) {
        self.folder = folder
    }

    var model: AppModel { AppDelegate.model! }
    var window: NSWindow { NSApp.windows.first { $0.isVisible && $0.canBecomeMain }! }
    var box: Box { model.selectedBox! }

    func run() async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The debug build shares settings with the real app; put them back afterwards.
        let savedSettings = ["printerName", "labelsPerBox", "mode"].map { ($0, UserDefaults.standard.object(forKey: $0)) }
        model.labelsPerBox = 1
        model.mode = .pack
        NSApp.activate()
        NSApp.appearance = NSAppearance(named: .aqua)
        await pause(1.5)
        if let printer = UserDefaults.standard.string(forKey: "selfTestPrinter") {
            model.printerName = printer
        }
        window.setContentSize(NSSize(width: 1120, height: 860))
        await pause(0.5)

        // First launch: a fresh label, cursor already in the room.
        check(model.store.boxes.count == 1 && box.number == 1, "starts with box 1 ready")
        check(focus == "room", "cursor starts in the room band (got \(focus))")
        snapshot("01-first-launch")

        // Type a room in lowercase, press Return.
        await type("kitchen")
        await pause(0.2)
        snapshot("02-typing-room")
        await key(.return)
        await pause(0.4)
        check(box.room == "Kitchen", "room tidied to “Kitchen” (got “\(box.room)”)")
        check(focus == "contents", "Return moves on to the contents (got \(focus))")

        // List what's inside, one per line.
        for (index, item) in ["Blender", "Pots & pans", "Spice rack", "Coffee maker", "Dish towels"].enumerated() {
            if index > 0 { await key(.return) }
            await type(item)
        }
        await pause(0.4)
        check(box.items == ["Blender", "Pots & pans", "Spice rack", "Coffee maker", "Dish towels"], "contents saved line by line")
        snapshot("03-filled")

        // ⌘P prints straight to the label printer, no dialog.
        await command("p")
        await pause(1.5)
        check(box.isPrinted, "⌘P printed box 1")
        check(model.justPrinted == box.id, "print button turns into Next Box")
        unfocus()
        await pause(0.4)
        snapshot("04-printed")

        // ⌘N: box 2, same room, cursor straight into the contents.
        await command("n")
        await pause(0.8)
        check(box.number == 2 && box.room == "Kitchen", "⌘N starts box 2 in the same room")
        check(focus == "contents", "new box puts the cursor in the contents (got \(focus))")
        await type("Mugs")
        await key(.return)
        await type("Wine glasses")
        var fragile = box
        fragile.fragile = true
        model.store.update(fragile)
        await pause(0.4)
        unfocus()
        await pause(0.3)
        snapshot("05-fragile")

        // Heavy too: the band splits in two, and the label doesn't lose any room.
        let roomBefore = LabelSpec.fitContents(for: box)
        var heavy = box
        heavy.heavy = true
        model.store.update(heavy)
        await pause(0.3)
        check(box.handling == [.fragile, .heavy] && LabelSpec.fitContents(for: box) == roomBefore, "Heavy shares the Fragile band")
        snapshot("05b-fragile-heavy")

        // ⌘N again on an empty box shouldn't pile up blanks.
        await command("n")
        await pause(0.6)
        await command("n")
        await pause(0.6)
        check(model.store.boxes.count == 3, "pressing ⌘N twice leaves one fresh box, not two (count \(model.store.boxes.count))")

        check(focus == "contents", "⌘N on a fresh box returns the cursor to it (got \(focus))")

        // Shift-Tab back to the room, rename it by typing over it.
        await key(.tab, shift: true)
        await pause(0.3)
        check(focus == "room", "Shift-Tab goes from the contents to the room (got \(focus))")
        NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil)
        await type("bedroom")
        await key(.tab)
        await pause(0.4)
        check(box.room == "Bedroom", "room retyped and tidied (got “\(box.room)”)")
        check(focus == "contents", "Tab goes from the room to the contents (got \(focus))")

        // A long list shrinks to fit, and says when it truly can't.
        let lots = (1...26).map { "Sweater \($0)" }
        for (index, item) in lots.enumerated() {
            if index > 0 { await key(.return) }
            await type(item)
        }
        await pause(0.5)
        let fit = LabelSpec.fitContents(for: box)
        check(fit.columns.count == 2 && fit.shown >= 24, "26 items flow into two columns (\(fit.columns.map(\.count)) at \(fit.fontSize) pt, \(fit.hidden) hidden)")
        unfocus()
        await pause(0.3)
        snapshot("06-overflow")

        check(model.store.suggestedRooms(excluding: box.id).first == "Kitchen", "the room buttons start with Kitchen")

        // ⌘F goes to Find with the cursor in the search: type, find the coffee maker.
        await command("f")
        await pause(0.6)
        check(model.mode == .find, "⌘F opens Find")
        snapshot("07a-find")
        await type("coffee")
        await pause(0.6)
        check(model.query == "coffee", "typing goes straight into the search (query “\(model.query)”)")
        let found = model.store.roomGroups(matching: model.query)
        check(found.map(\.room) == ["Kitchen"] && found.flatMap(\.boxes).map(\.number) == [1], "searching “coffee” finds box 1 in the Kitchen")
        snapshot("07-search")

        // Narrow Find to one room, then back to Pack to edit what it found.
        model.query = ""
        model.roomScope = "bedroom"
        await pause(0.4)
        snapshot("07b-find-room")
        model.roomScope = nil
        model.edit(found[0].boxes[0].id)
        await pause(0.4)
        check(model.mode == .pack && box.number == 1, "Edit takes box 1 back to Pack")

        // Delete box 3, then undo.
        model.selection = model.store.boxes.last?.id
        unfocus()
        await pause(0.3)
        model.deleteSelected()
        await endEvent()
        await pause(0.3)
        check(model.store.boxes.count == 2, "box 3 deleted")
        if window.isKeyWindow {
            await command("z")
        } else {
            // Launched in the background, macOS won't make us key, so the menu can't see the window.
            NSApp.sendAction(Selector(("undo:")), to: window, from: nil)
            log.append("      (window not key — sent undo: to the window instead of pressing ⌘Z)")
        }
        await pause(0.5)
        check(model.store.boxes.count == 3 && model.store.boxes.last?.number == 3, "⌘Z brings box 3 back")

        // ⇧⌘P prints every unprinted label at once.
        let unprinted = model.store.unprinted.count
        await command("p", shift: true)
        await pause(1.5)
        if !model.store.unprinted.isEmpty, let file = NSApp.mainMenu?.items.first(where: { $0.title == "File" })?.submenu,
           let index = file.items.firstIndex(where: { $0.title == "Print All Unprinted Labels" }) {
            log.append("      (synthetic ⇧⌘P didn't match; choosing File › Print All Unprinted Labels instead)")
            file.performActionForItem(at: index)
            await pause(1.5)
        }
        check(unprinted == 2 && model.store.unprinted.isEmpty, "⇧⌘P printed the \(unprinted) remaining labels")

        // A room of your own: "+ Add Room", type it, Return.
        await command("n")
        await pause(0.8)
        let fourth = box.id
        model.isAddingRoom = true
        await pause(0.6)
        check(focus == "add room", "+ Add Room opens a field with the cursor in it (got \(focus))")
        await type("laundry room")
        snapshot("09-adding-room")
        await key(.return)
        await pause(0.6)
        check(box.id == fourth && box.room == "Laundry Room", "the new room goes on the label, tidied (got “\(box.room)”)")
        check(model.store.suggestedRooms(excluding: box.id).last == "Laundry Room", "and joins the room buttons for good")
        check(!model.isAddingRoom, "the field closes back into + Add Room")
        check(focus == "contents", "the cursor moves on to the contents (got \(focus))")
        await type("Detergent")
        unfocus()
        await pause(0.3)

        // Two labels per box, remembered.
        model.labelsPerBox = 2
        await pause(0.3)
        check(UserDefaults.standard.integer(forKey: "labelsPerBox") == 2, "labels per box is saved")
        check(AppModel(store: BoxStore(fileURL: nil)).labelsPerBox == 2, "and comes back next launch")
        snapshot("10-custom-room")
        await command("p")
        await pause(1.5)
        check(box.isPrinted, "⌘P printed box \(box.number) twice (see the CUPS job)")
        model.labelsPerBox = 1

        // Dark mode.
        model.selection = model.store.boxes.first?.id
        NSApp.appearance = NSAppearance(named: .darkAqua)
        await pause(0.8)
        snapshot("08-dark")
        model.mode = .find
        await pause(0.6)
        snapshot("08b-dark-find")
        model.mode = .pack
        NSApp.appearance = NSAppearance(named: .aqua)

        model.isShowingPrinterHelp = true
        await pause(1.0)
        if let sheet = window.attachedSheet { snapshot("11-printer-help", of: sheet) }
        model.isShowingPrinterHelp = false
        await pause(0.5)

        // Before the Zebra is set up, the label says how to fix that.
        model.printerName = nil
        model.justPrinted = nil
        model.selection = model.store.boxes.last?.id
        await pause(0.5)
        snapshot("12-no-label-printer")

        try? LabelPrinting.pdf(for: model.store.boxes).write(to: folder.appending(path: "labels.pdf"))
        model.store.saveNow()

        log.append(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        try? log.joined(separator: "\n").write(to: folder.appending(path: "selftest.log"), atomically: true, encoding: .utf8)
        // `exit` skips `defer`, so restore by hand.
        for (key, value) in savedSettings { UserDefaults.standard.set(value, forKey: key) }
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: Helpers

    func check(_ condition: Bool, _ message: String) {
        log.append((condition ? "PASS  " : "FAIL  ") + message)
        if !condition { failures += 1 }
    }

    func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Which part of the label has the cursor.
    var focus: String {
        guard let textView = window.firstResponder as? NSTextView else { return "nothing" }
        if textView.isFieldEditor {
            if textView.delegate is NSSearchField { return "search" }
            return (textView.delegate as? NSTextField)?.accessibilityLabel() == "Room" ? "room" : "add room"
        }
        return textView.delegate is ContentsEditor.Coordinator ? "contents" : "other"
    }

    func type(_ text: String) async {
        guard let textView = window.firstResponder as? NSTextView else {
            check(false, "nowhere to type “\(text)”")
            return
        }
        textView.insertText(text, replacementRange: textView.selectedRange())
        await endEvent()
    }

    /// AppKit closes undo groups after each event it dispatches; let it.
    func endEvent() async {
        NSApp.postEvent(NSEvent.otherEvent(
            with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, subtype: 0, data1: 0, data2: 0
        )!, atStart: false)
        await pause(0.05)
    }

    enum Key: UInt16 {
        case `return` = 36, tab = 48
    }

    func key(_ key: Key, shift: Bool = false) async {
        // A real Shift-Tab arrives as the back-tab character, not a tab.
        let characters = key == .return ? "\r" : shift ? "\u{19}" : "\t"
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: shift ? [.shift] : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: key.rawValue
            )!
            NSApp.postEvent(event, atStart: false)
        }
        await pause(0.1)
    }

    func command(_ character: String, shift: Bool = false) async {
        let codes: [String: UInt16] = ["n": 45, "p": 35, "f": 3, "z": 6]
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: shift ? [.command, .shift] : [.command],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: shift ? character.uppercased() : character,
            charactersIgnoringModifiers: shift ? character.uppercased() : character,
            isARepeat: false, keyCode: codes[character] ?? 0
        )!
        NSApp.postEvent(event, atStart: false)
        await pause(0.1)
    }

    func unfocus() {
        window.makeFirstResponder(nil)
    }

    func snapshot(_ name: String, of target: NSWindow? = nil) {
        let window = target ?? window
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))

        // Glass panels don't draw through cacheDisplay; the layer tree shows what's on them.
        guard let layer = view.layer,
              let layered = view.bitmapImageRepForCachingDisplay(in: view.bounds),
              let context = NSGraphicsContext(bitmapImageRep: layered)
        else { return }
        layer.render(in: context.cgContext)
        try? layered.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-layers.png"))

        // The sidebar list on its own.
        if let table = descendants(of: view).first(where: { $0 is NSTableView }),
           let rep = table.bitmapImageRepForCachingDisplay(in: table.bounds) {
            table.cacheDisplay(in: table.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-sidebar.png"))
        }
    }

    func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants)
    }
}
#endif
