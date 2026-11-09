import BoxesKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 380)
        } detail: {
            if let box = model.selectedBox {
                LabelStage(boxID: box.id)
            } else {
                ContentUnavailableView {
                    Label("No Box Selected", systemImage: "shippingbox")
                } description: {
                    Text("Pick a box on the left, or start a new one.")
                } actions: {
                    Button("New Box") { model.newBox() }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KraftBackground())
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Box", systemImage: "plus") { model.newBox() }
                    .help("Start the next box  ⌘N")
            }
        }
        .frame(minWidth: 820, minHeight: 640)
        .sheet(isPresented: $model.isShowingPrinterHelp) {
            PrinterHelp()
        }
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { model.undoManager = undoManager }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Plugging in a printer and coming back should just work.
            model.refreshPrinters()
        }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @FocusState private var searchFocused: Bool

    var body: some View {
        @Bindable var model = model
        let boxes = model.visibleBoxes

        List(selection: $model.selection) {
            ForEach(boxes) { box in
                BoxRow(box: box, query: model.query)
                    .tag(box.id)
                    .contextMenu {
                        Button("Print Label") {
                            model.selection = box.id
                            model.printSelected()
                        }
                        Divider()
                        Button("Delete Box \(box.number)", role: .destructive) { model.delete(box.id) }
                    }
            }
        }
        .overlay {
            if boxes.isEmpty, !model.query.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
        }
        .searchable(text: $model.query, placement: .sidebar, prompt: "Find anything")
        .searchFocused($searchFocused)
        .onChange(of: model.isSearchFocused) {
            if model.isSearchFocused {
                searchFocused = true
                model.isSearchFocused = false
            }
        }
        .onDeleteCommand { model.deleteSelected() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarFooter()
        }
    }
}

struct BoxRow: View {
    var box: Box
    var query: String

    var body: some View {
        HStack(spacing: 12) {
            Text(String(box.number))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .frame(minWidth: 34, minHeight: 30)
                .padding(.horizontal, 2)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(box.roomName.isEmpty ? "No room yet" : box.roomName)
                    .font(.headline)
                    .foregroundStyle(box.roomName.isEmpty ? .secondary : .primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if !box.isPrinted, !box.isBlank {
                Circle()
                    .fill(Theme.unprinted)
                    .frame(width: 7, height: 7)
                    .help("Label not printed yet")
            }
        }
        .padding(.vertical, 3)
    }

    private var subtitle: String {
        let matches = BoxStore.matchingItems(in: box, for: query)
        let shown = matches.isEmpty ? box.items : matches
        if shown.isEmpty {
            return box.handling.isEmpty ? "Nothing listed yet" : box.handling.map(\.title).joined(separator: ", ")
        }
        return shown.joined(separator: ", ")
    }
}

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let total = model.store.boxes.count
        let unprinted = model.store.unprinted.count

        HStack(spacing: 6) {
            Text(total == 1 ? "1 box" : "\(total) boxes")
            if unprinted > 0 {
                Text("·")
                Circle().fill(Theme.unprinted).frame(width: 6, height: 6)
                Text("\(unprinted) not printed")
                Spacer(minLength: 4)
                if unprinted > 1 {
                    Button("Print All") { model.printUnprinted() }
                        .buttonStyle(.link)
                        .help("Print every label that isn't on a box yet  ⇧⌘P")
                }
            } else {
                Spacer(minLength: 0)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}
