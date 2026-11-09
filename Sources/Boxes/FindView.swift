import BoxesKit
import SwiftUI

// MARK: - Rooms

/// Find's sidebar: every room and how many boxes it has, or how many match the search.
struct RoomList: View {
    @Environment(AppModel.self) private var model

    /// The "All Rooms" row; can't clash with a room, which is never blank inside.
    static let allRooms = "\u{0}all"

    var body: some View {
        let rooms = model.store.roomGroups()
        let isSearching = !model.query.isEmpty
        let found = isSearching ? model.store.roomGroups(matching: model.query) : rooms
        let counts = Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0.boxes.count) })
        let scope = Binding<String?>(
            get: { model.roomScope ?? Self.allRooms },
            set: { model.roomScope = $0 == Self.allRooms ? nil : $0 }
        )

        List(selection: scope) {
            row("All Rooms", symbol: "house", count: found.reduce(0) { $0 + $1.boxes.count }, dimmed: false)
                .tag(Self.allRooms)

            Section("Rooms") {
                ForEach(rooms) { group in
                    let count = counts[group.id] ?? 0
                    row(group.title, symbol: Self.symbol(for: group.room), count: count, dimmed: isSearching && count == 0)
                        .tag(group.id)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarFooter()
        }
    }

    private func row(_ title: String, symbol: String, count: Int, dimmed: Bool) -> some View {
        Label(title, systemImage: symbol)
            .badge(count)
            .opacity(dimmed ? 0.4 : 1)
    }

    /// A little picture for the rooms people usually have.
    static func symbol(for room: String) -> String {
        let words = room.lowercased().split(whereSeparator: { !$0.isLetter })
        let symbols: [(prefixes: [String], symbol: String)] = [
            (["bath", "powder"], "shower"),
            (["kitchen", "dining", "pantry"], "fork.knife"),
            (["living", "family", "den", "lounge"], "sofa"),
            (["bed", "nursery", "guest", "kid"], "bed.double"),
            (["office", "study"], "desktopcomputer"),
            (["garage", "shed"], "car"),
            (["laundry"], "washer"),
            (["attic", "basement", "storage", "closet"], "archivebox"),
        ]
        if words.isEmpty { return "questionmark.square.dashed" }
        for entry in symbols where words.contains(where: { word in entry.prefixes.contains { word.hasPrefix($0) } }) {
            return entry.symbol
        }
        return "door.left.hand.closed"
    }
}

extension RoomGroup {
    var title: String { room.isEmpty ? "No Room" : room }
}

// MARK: - Find

/// Look things up: every room, every box, and what's inside, with one search over all of it.
struct FindView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rooms = model.store.roomGroups()
        let found = model.query.isEmpty ? rooms : model.store.roomGroups(matching: model.query)
        // A room picked on the left that has since emptied out shows every room again.
        let scope = rooms.first { $0.id == model.roomScope }
        let shown = scope.map { scope in found.filter { $0.id == scope.id } } ?? found

        VStack(spacing: 0) {
            FindHeader(summary: summary(shown: shown, scope: scope))

            if rooms.isEmpty {
                ContentUnavailableView {
                    Label("Nothing Packed Yet", systemImage: "shippingbox")
                } description: {
                    Text("Boxes show up here once they have a room or something listed.")
                } actions: {
                    Button("Pack a Box") { model.newBox() }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxHeight: .infinity)
            } else if shown.isEmpty, let scope, !found.isEmpty {
                ContentUnavailableView {
                    Label("Not in \(scope.title)", systemImage: "magnifyingglass")
                } description: {
                    Text("“\(model.query)” is in \(Self.count(found.reduce(0) { $0 + $1.boxes.count }, "box", "boxes")) in other rooms.")
                } actions: {
                    Button("Search All Rooms") { model.roomScope = nil }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxHeight: .infinity)
            } else if shown.isEmpty {
                ContentUnavailableView.search(text: model.query)
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 30) {
                        ForEach(shown) { group in
                            RoomSection(group: group)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KraftBackground())
    }

    private func summary(shown: [RoomGroup], scope: RoomGroup?) -> String {
        let boxes = shown.reduce(0) { $0 + $1.boxes.count }
        if !model.query.isEmpty {
            guard boxes > 0 else { return "" }
            return "Found in \(Self.count(boxes, "box", "boxes"))" + (scope.map { " in \($0.title)" } ?? "")
        }
        if let scope {
            return "\(Self.count(boxes, "box", "boxes")) in \(scope.title)"
        }
        return "\(Self.count(boxes, "box", "boxes")) in \(Self.count(shown.count, "room", "rooms"))"
    }

    static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }
}

/// The big search field, with a line underneath saying what's showing.
struct FindHeader: View {
    var summary: String
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.quietText)
                TextField("", text: $model.query)
                    .textFieldStyle(.plain)
                    .focusEffectDisabled()
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .focused($isFocused)
                    .onExitCommand { model.query = "" }
                    .accessibilityLabel("Find")
                    .overlay(alignment: .leading) {
                        if model.query.isEmpty {
                            Text("Find anything: coffee, Kitchen, box 12")
                                .font(.system(size: 19, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.quietText.opacity(0.6))
                                .lineLimit(1)
                                .allowsHitTesting(false)
                        }
                    }
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                        isFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.quietText)
                    .help("Clear the search")
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 50)
            .background {
                Capsule()
                    .fill(Theme.field)
                    .strokeBorder(Theme.ink.opacity(isFocused ? 0.55 : 0.12), lineWidth: 1.5)
            }
            .frame(maxWidth: 640)

            Text(summary)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.quietText)
                .padding(.leading, 20)
        }
        .padding(.horizontal, 28)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Opening Find puts the cursor straight in the search.
        .onAppear { Task { takeFocus(force: true) } }
        .onChange(of: model.isSearchFocused) { takeFocus(force: false) }
    }

    private func takeFocus(force: Bool) {
        guard force || model.isSearchFocused else { return }
        model.isSearchFocused = false
        isFocused = true
    }
}

// MARK: - A room's boxes

struct RoomSection: View {
    var group: RoomGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // The room in a black band, the way it reads on the labels.
            HStack(spacing: 10) {
                Text(group.title)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.onInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Theme.ink, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(FindView.count(group.boxes.count, "box", "boxes"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.quietText)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 14, alignment: .top)],
                alignment: .leading,
                spacing: 14
            ) {
                ForEach(group.boxes) { box in
                    BoxCard(box: box)
                }
            }
        }
    }
}

/// A box at a glance, like a small copy of its label: the number, what's
/// inside, and FRAGILE / HEAVY. Double-click to edit its label.
struct BoxCard: View {
    var box: Box
    @Environment(AppModel.self) private var model
    @State private var isExpanded = false
    @State private var isHovered = false

    /// Past this many things, a card shows the first few and "+ N more".
    static let preview = 8

    var body: some View {
        let words = BoxStore.searchWords(model.query)
        let matches = BoxStore.matchingItems(in: box, for: model.query)
        let items = box.items
        // While searching, a card shows just the things that matched.
        let collapsed = !matches.isEmpty ? matches
            : items.count > Self.preview + 1 ? Array(items.prefix(Self.preview))
            : items
        let hidden = items.count - collapsed.count
        let listed = isExpanded ? items : collapsed
        let isSelected = model.selection == box.id

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("BOX")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(2.5)
                Text(highlighted(String(box.number), words: words.filter { $0 == String(box.number) }))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()

                Spacer(minLength: 0)

                if isHovered || isSelected {
                    Button("Edit") { model.edit(box.id) }
                        .buttonStyle(CardButtonStyle())
                        .help("Edit this label in Pack")
                } else if !box.isPrinted {
                    Circle()
                        .fill(Theme.unprinted)
                        .frame(width: 7, height: 7)
                        .help("Label not printed yet")
                }
            }

            Rectangle()
                .frame(height: 2)

            VStack(alignment: .leading, spacing: 5) {
                if items.isEmpty {
                    Text("Nothing listed")
                        .foregroundStyle(.black.opacity(0.4))
                }
                ForEach(Array(listed.enumerated()), id: \.offset) { _, item in
                    Text(highlighted(item, words: words))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if hidden > 0 {
                    Button(isExpanded ? "Show less" : "+ \(hidden) more") {
                        withAnimation(.snappy(duration: 0.2)) { isExpanded.toggle() }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.black.opacity(0.5))
                }
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))

            if !box.handling.isEmpty {
                HStack(spacing: 6) {
                    ForEach(box.handling, id: \.self) { handling in
                        Label(handling.title.uppercased(), systemImage: handling.symbol)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black, in: Capsule())
                    }
                }
            }
        }
        // Cards are labels, so they stay black on white in dark mode too.
        .foregroundStyle(.black)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                .shadow(color: .black.opacity(isHovered ? 0.2 : 0.12), radius: isHovered ? 12 : 6, y: isHovered ? 6 : 3)
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture(count: 2) { model.edit(box.id) }
        .simultaneousGesture(TapGesture().onEnded { model.selection = box.id })
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.15), value: isHovered)
        .contextMenu {
            Button("Edit Label") { model.edit(box.id) }
            Button("Print Label") {
                model.selection = box.id
                model.printSelected()
            }
            Divider()
            Button("Delete Box \(box.number)", role: .destructive) { model.delete(box.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Edit Label") { model.edit(box.id) }
    }

    /// The text with every search word marked, like a highlighter pen.
    private func highlighted(_ text: String, words: [String]) -> AttributedString {
        var result = AttributedString(text)
        for word in words where !word.isEmpty {
            var start = result.startIndex
            while start < result.endIndex,
                  let range = result[start...].range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                result[range].backgroundColor = Theme.highlight
                start = range.upperBound
            }
        }
        return result
    }
}

/// A small black pill, for buttons on a card.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(.black.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
    }
}
