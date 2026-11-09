import AppKit
import BoxesKit
import SwiftUI

@main
struct BoxesApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var model: AppModel

    init() {
        // `-dataPath /some/file.json` keeps a test run away from your real boxes.
        let path = UserDefaults.standard.string(forKey: "dataPath")
        let store = BoxStore(fileURL: path.map { URL(filePath: $0) } ?? BoxStore.defaultFileURL)
        let model = AppModel(store: store)
        _model = State(initialValue: model)
        AppDelegate.store = store
        AppDelegate.model = model
    }

    var body: some Scene {
        Window("Boxes", id: "main") {
            ContentView()
                .environment(model)
        }
        .defaultSize(width: 1120, height: 860)
        .commands {
            BoxCommands(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var store: BoxStore?
    static var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        SelfTest.startIfRequested()
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        Self.store?.saveNow()
    }
}

/// Menu items stay enabled and quietly do nothing when there's nothing to act on:
/// SwiftUI doesn't re-check `.disabled` here when the boxes change.
struct BoxCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Box") { model.newBox() }
                .keyboardShortcut("n")
        }
        CommandGroup(replacing: .printItem) {
            Button("Print Label") { model.printSelected() }
                .keyboardShortcut("p")
            Button("Print Label…") { model.printSelected(showingPanel: true) }
                .keyboardShortcut("p", modifiers: [.command, .option])
            Button("Print All Unprinted Labels") { model.printUnprinted() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Delete Box") { model.deleteSelected() }
        }
        CommandGroup(after: .textEditing) {
            Button("Find a Box…") { model.find() }
                .keyboardShortcut("f")
        }
        CommandGroup(before: .sidebar) {
            Button("Pack") { model.mode = .pack }
                .keyboardShortcut("1")
            Button("Find") { model.mode = .find }
                .keyboardShortcut("2")
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Setting Up a Zebra Printer…") { model.isShowingPrinterHelp = true }
        }
    }
}
