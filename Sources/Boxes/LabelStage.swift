import AppKit
import BoxesKit
import SwiftUI

/// The main screen: the label you're writing, sitting on a piece of cardboard.
struct LabelStage: View {
    @Environment(AppModel.self) private var model
    var boxID: Box.ID

    var body: some View {
        let box = Binding(
            get: { model.store[boxID] ?? Box(number: 0) },
            set: { model.store.update($0) }
        )

        GeometryReader { proxy in
            let scale = Self.labelScale(for: proxy.size)
            let labelWidth = LabelSpec.size.width * scale

            VStack(spacing: 22) {
                RoomChips(boxID: boxID, current: box.wrappedValue.roomName)
                    .frame(maxWidth: max(labelWidth + 200, 440))

                EditableLabel(box: box, scale: scale)
                    .id(boxID)
                    .transition(.push(from: .trailing))

                ActionBar(box: box, width: labelWidth)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.vertical, 20)
        .background {
            KraftBackground()
                // Clicking the cardboard puts the pen down, so the label reads as finished.
                .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil) }
        }
    }

    /// As big as the window allows, so it's readable from the other side of the room.
    static func labelScale(for size: CGSize) -> CGFloat {
        let byHeight = (size.height - 190) / LabelSpec.size.height
        let byWidth = (size.width - 120) / LabelSpec.size.width
        return max(0.75, min(byHeight, byWidth, 1.7))
    }
}

// MARK: - The label, editable in place

struct EditableLabel: View {
    @Binding var box: Box
    var scale: CGFloat

    @Environment(AppModel.self) private var model
    @State private var roomFocus = 0
    @State private var contentsFocus = 0
    @State private var isEditingContents = false

    var body: some View {
        let s = scale
        let fit = LabelSpec.fitContents(for: box)
        let hasRoom = !box.roomName.isEmpty
        let placeholder = Color.black.opacity(0.28)

        LabelFace(number: box.number, handling: box.handling, bandFilled: hasRoom, scale: s) {
            RoomField(
                text: $box.room,
                font: LabelFont.room(LabelSpec.roomFontSize(for: hasRoom ? box.roomName : "Which room?") * s),
                textColor: hasRoom ? .white : .black,
                placeholder: "Which room?",
                placeholderColor: NSColor.black.withAlphaComponent(0.28),
                focusRequest: roomFocus,
                onEndEditing: tidyRoom,
                onNext: {
                    tidyRoom()
                    model.store.addRoom(box.room)
                    contentsFocus += 1
                }
            )
            .padding(.horizontal, LabelSpec.bandTextInset * s)
        } contents: {
            // You type a plain list. When it's long enough to need two columns
            // or a "+ N more", the label shows that layout whenever you're not typing.
            let showsPrintLayout = !fit.isPlainList && !isEditingContents
            ContentsEditor(
                text: $box.contents,
                fontSize: fit.fontSize * s,
                paragraphSpacing: fit.paragraphSpacing * s,
                focusRequest: contentsFocus,
                onPrevious: { roomFocus += 1 },
                isEditing: $isEditingContents
            )
            .opacity(showsPrintLayout ? 0 : 1)
            .overlay(alignment: .topLeading) {
                if showsPrintLayout {
                    LabelContents(fit: fit, scale: s)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .onTapGesture { contentsFocus += 1 }
                }
            }
            .overlay(alignment: .topLeading) {
                if box.contents.isEmpty {
                    VStack(alignment: .leading, spacing: 4 * s) {
                        Text("What's inside?")
                            .font(Font(LabelFont.item(fit.fontSize * s)))
                        Text("One thing per line")
                            .font(Font(LabelFont.rounded(11 * s, .medium)))
                    }
                    .foregroundStyle(placeholder)
                    .allowsHitTesting(false)
                }
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 12 * s, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.10), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.18), radius: 24, y: 14)
        }
        .onAppear { Task { takePendingFocus() } }
        .onChange(of: model.pendingFocus) { takePendingFocus() }
    }

    private func tidyRoom() {
        let tidy = model.store.tidyRoom(box.room, excluding: box.id)
        if tidy != box.room { box.room = tidy }
    }

    private func takePendingFocus() {
        // During the slide to a new box both labels are on screen; only the right one answers.
        guard let request = model.pendingFocus, request.box == box.id else { return }
        model.pendingFocus = nil
        switch request.field {
        case .room: roomFocus += 1
        case .contents: contentsFocus += 1
        }
    }
}

// MARK: - Rooms

struct RoomChips: View {
    var boxID: Box.ID
    var current: String
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(model.store.suggestedRooms(excluding: boxID), id: \.self) { room in
                Button(room) { model.setRoom(room, for: boxID) }
                    .buttonStyle(ChipStyle(isSelected: room.caseInsensitiveCompare(current) == .orderedSame))
                    .contextMenu {
                        if model.store.canRemoveRoom(room, excluding: boxID) {
                            Button("Remove “\(room)”") { model.store.removeRoom(room) }
                        }
                    }
            }
            AddRoomChip(boxID: boxID)
        }
    }
}

/// "+ Add Room" turns into a little text field right where it sits. Type a
/// name, press Return, and it's on the label and in the list for good.
struct AddRoomChip: View {
    var boxID: Box.ID
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        if model.isAddingRoom {
            TextField("Room name", text: $name)
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.chipText)
                .frame(width: 128)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Theme.chipFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.6), lineWidth: 1.5))
                .focused($isFocused)
                .onSubmit(finish)
                .onExitCommand(perform: cancel)
                .onChange(of: isFocused) {
                    // Clicking away keeps what you typed, the same as pressing Return.
                    if !isFocused { finish() }
                }
                .onAppear { isFocused = true }
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        } else {
            Button {
                withAnimation(.snappy(duration: 0.2)) { model.isAddingRoom = true }
            } label: {
                Label("Add Room", systemImage: "plus")
            }
            .buttonStyle(ChipStyle(isDashed: true))
            .help("Add a room of your own, like Laundry Room")
        }
    }

    private func finish() {
        guard model.isAddingRoom else { return }
        let typed = name
        name = ""
        withAnimation(.snappy(duration: 0.2)) { model.isAddingRoom = false }
        if !typed.trimmingCharacters(in: .whitespaces).isEmpty {
            model.addRoom(typed, to: boxID)
        }
    }

    private func cancel() {
        name = ""
        withAnimation(.snappy(duration: 0.2)) { model.isAddingRoom = false }
    }
}

// MARK: - Fragile, Heavy and Print

struct ActionBar: View {
    @Binding var box: Box
    var width: CGFloat
    @Environment(AppModel.self) private var model

    var body: some View {
        let justPrinted = model.justPrinted == box.id && box.isPrinted
        let hidden = LabelSpec.fitContents(for: box).hidden

        VStack(spacing: 10) {
            HStack {
                Toggle(isOn: $box.fragile) {
                    Label("Fragile", systemImage: box.fragile ? "wineglass.fill" : "wineglass")
                }
                .toggleStyle(ChipToggleStyle())
                .help("Add a FRAGILE band to the label")

                Toggle(isOn: $box.heavy) {
                    Label("Heavy", systemImage: box.heavy ? "scalemass.fill" : "scalemass")
                }
                .toggleStyle(ChipToggleStyle())
                .help("Add a HEAVY band to the label")

                Spacer()

                if justPrinted {
                    Button { model.newBox() } label: {
                        HStack(spacing: 8) {
                            Text("Next Box")
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .help("Start box \(model.store.nextNumber)  ⌘N")
                    .transition(.blurReplace)
                } else {
                    PrintButton(title: box.isPrinted ? "Print Again" : "Print Label")
                        .transition(.blurReplace)
                }
            }

            HStack(spacing: 6) {
                if hidden > 0 {
                    Label("\(hidden) won't fit", systemImage: "exclamationmark.triangle.fill")
                        .help("The label will end with “\(LabelSpec.moreLine(hidden))”. Try shorter names, or split the list.")
                } else if box.isPrinted {
                    Label {
                        Text("Printed").foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                Spacer(minLength: 8)
                if justPrinted {
                    Button("Print Again") { model.printSelected() }
                        .buttonStyle(.link)
                } else {
                    PrinterMenu()
                }
            }
            .font(.callout)
            .foregroundStyle(Theme.quietText)
        }
        // Room for Fragile, Heavy and Print side by side, even when the label is small.
        .frame(width: max(width, 420))
    }
}

/// The big Print button, with how many labels per box on its right-hand end.
struct PrintButton: View {
    var title: String
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        HStack(spacing: 0) {
            Button { model.printSelected() } label: {
                Label(title, systemImage: "printer.fill")
                    .padding(.leading, 22)
                    .padding(.trailing, 14)
                    .frame(height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(InkSegmentStyle())
            .help(model.labelsPerBox == 1 ? "Print this label  ⌘P" : "Print \(model.labelsPerBox) of this label  ⌘P")

            Rectangle()
                .fill(Theme.onInk.opacity(0.3))
                .frame(width: 1, height: 22)

            Menu {
                Picker("Labels per Box", selection: $model.labelsPerBox) {
                    ForEach(LabelPrinting.copiesRange, id: \.self) { count in
                        Text(count == 1 ? "1 label per box" : "\(count) labels per box").tag(count)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 4) {
                    Text("×\(model.labelsPerBox)")
                        .monospacedDigit()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .frame(height: 42)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(InkSegmentStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Labels per box. Boxes remembers this for every label.")
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(Theme.onInk)
        .background(Theme.ink, in: Capsule())
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }
}

/// One half of the split Print button: no chrome of its own, just a press.
struct InkSegmentStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Theme.onInk.opacity(configuration.isPressed ? 0.15 : 0))
    }
}

struct PrinterMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        if model.printerName == nil {
            // No label printer found: point straight at the fix.
            Button("Set up your Zebra") { model.isShowingPrinterHelp = true }
                .buttonStyle(.link)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.ink)
            if !model.printers.isEmpty {
                Text("·")
            }
        }
        if !model.printers.isEmpty {
            Menu {
                Picker("Print On", selection: $model.printerName) {
                    ForEach(model.printers, id: \.self) { name in
                        Text(name).tag(Optional(name))
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Setting Up a Zebra Printer…") { model.isShowingPrinterHelp = true }
            } label: {
                Text(model.printerName ?? "Other printers")
                    .foregroundStyle(model.printerName == nil ? Theme.quietText : Theme.ink)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.visible)
            .fixedSize()
            .help("Which printer labels go to")
        }
    }
}

// MARK: - Cardboard

struct KraftBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.kraftTop, Theme.kraftBottom], startPoint: .top, endPoint: .bottom)
            // A few fibres, barely there, so it reads as cardboard rather than beige.
            Canvas { context, size in
                var generator = SeededGenerator(seed: 7)
                for _ in 0..<Int(size.width * size.height / 900) {
                    let x = CGFloat.random(in: 0..<size.width, using: &generator)
                    let y = CGFloat.random(in: 0..<size.height, using: &generator)
                    let length = CGFloat.random(in: 2..<7, using: &generator)
                    let angle = CGFloat.random(in: 0..<CGFloat.pi, using: &generator)
                    var fibre = Path()
                    fibre.move(to: CGPoint(x: x, y: y))
                    fibre.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                    context.stroke(fibre, with: .color(.black.opacity(0.05)), lineWidth: 1)
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Layout

/// Lays chips out in centered rows, wrapping when they run out of room.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(of: subviews, fitting: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(of: subviews, fitting: bounds.width) {
            var x = bounds.midX - row.width / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(of subviews: Subviews, fitting maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let widthWithItem = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if widthWithItem > maxWidth, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
