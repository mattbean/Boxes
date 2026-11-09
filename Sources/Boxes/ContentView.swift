import BoxesKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            Group {
                switch model.mode {
                case .pack: Sidebar()
                case .find: RoomList()
                }
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 380)
        } detail: {
            switch model.mode {
            case .pack: packDetail
            case .find: FindView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $model.mode) {
                    ForEach(AppMode.allCases, id: \.self) { mode in
                        Label(mode.title, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelStyle(.titleAndIcon)
                .help("Pack to write labels, Find to look up what’s where  ⌘1 ⌘2")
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

    @ViewBuilder private var packDetail: some View {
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
}

// MARK: - Sidebar

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selection) {
            ForEach(model.visibleBoxes) { box in
                BoxRow(box: box)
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
        .onDeleteCommand { model.deleteSelected() }
        // A bar rather than an inset, so rows scrolling under it fade like they do under the toolbar.
        .safeAreaBar(edge: .top, spacing: 0) {
            NewBoxButton()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarFooter()
        }
    }
}

/// Pinned above the list, right where the new box will appear, and says which one it'll be.
struct NewBoxButton: View {
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let next = model.upcomingBox

        Button { model.newBox() } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .frame(minWidth: 34, minHeight: 30)
                    .padding(.horizontal, 2)
                    .background {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text("New Box")
                        .font(.headline)
                    Text(next.room.isEmpty ? "Box \(next.number)" : "Box \(next.number) · \(next.room)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text("⌘N")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(.primary.opacity(isHovered ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .help("Start box \(next.number)  ⌘N")
    }
}

struct BoxRow: View {
    var box: Box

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
        if box.items.isEmpty {
            return box.handling.isEmpty ? "Nothing listed yet" : box.handling.map(\.title).joined(separator: ", ")
        }
        return box.items.joined(separator: ", ")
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
