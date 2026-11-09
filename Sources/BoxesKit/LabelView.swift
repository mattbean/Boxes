import SwiftUI

/// The layout of a label: room band, box number, contents, and an optional
/// FRAGILE / HEAVY band. The room and contents are slots, so the same face is used for
/// printing (plain text) and for editing (text fields), and what you see on
/// screen is what comes out of the printer.
public struct LabelFace<Room: View, Contents: View>: View {
    var number: Int
    var handling: [Handling]
    /// An empty room prints as an outline you can write in by hand.
    var bandFilled: Bool
    /// 1 is real size.
    var scale: CGFloat
    @ViewBuilder var room: () -> Room
    @ViewBuilder var contents: () -> Contents

    public init(
        number: Int,
        handling: [Handling],
        bandFilled: Bool,
        scale: CGFloat,
        @ViewBuilder room: @escaping () -> Room,
        @ViewBuilder contents: @escaping () -> Contents
    ) {
        self.number = number
        self.handling = handling
        self.bandFilled = bandFilled
        self.scale = scale
        self.room = room
        self.contents = contents
    }

    public var body: some View {
        let s = scale
        let width = LabelSpec.innerWidth * s
        let band = RoundedRectangle(cornerRadius: LabelSpec.bandRadius * s, style: .continuous)

        VStack(spacing: 0) {
            room()
                .frame(width: width, height: LabelSpec.bandHeight * s)
                .background {
                    if bandFilled {
                        band.fill(.black)
                    } else {
                        band.strokeBorder(.black, lineWidth: 3 * s)
                    }
                }

            Text("BOX")
                .font(Font(LabelFont.caption(12 * s)))
                .tracking(4 * s)
                .frame(height: LabelSpec.captionHeight * s)
                .padding(.top, LabelSpec.gap * s)

            Text(String(number))
                .font(Font(LabelFont.number(LabelSpec.numberFontSize(for: number) * s)))
                .lineLimit(1)
                .frame(width: width, height: LabelSpec.numberHeight * s)

            Rectangle()
                .frame(width: width, height: LabelSpec.ruleHeight * s)
                .padding(.top, LabelSpec.gap / 2 * s)
                .padding(.bottom, LabelSpec.gap * s)

            contents()
                .frame(width: width, height: LabelSpec.contentsHeight(handlingBand: !handling.isEmpty) * s, alignment: .topLeading)
                .clipped()

            if !handling.isEmpty {
                HandlingBand(handling: handling, scale: s)
                    .frame(width: width, height: LabelSpec.handlingHeight * s)
                    .padding(.top, LabelSpec.gap * s)
            }
        }
        .padding(LabelSpec.margin * s)
        .frame(width: LabelSpec.size.width * s, height: LabelSpec.size.height * s, alignment: .top)
        .foregroundStyle(.black)
    }
}

/// FRAGILE, HEAVY, or both side by side, white on black. One warning gets its
/// small print too; two split the band and keep just the big words.
struct HandlingBand: View {
    var handling: [Handling]
    var scale: CGFloat

    var body: some View {
        let s = scale
        // Split in two, each word gets a little smaller so it doesn't crowd the divider.
        let split = handling.count > 1
        HStack(spacing: 0) {
            ForEach(Array(handling.enumerated()), id: \.element) { index, mark in
                if index > 0 {
                    Rectangle()
                        .frame(width: 2 * s)
                        .padding(.vertical, 8 * s)
                }
                HStack(spacing: (split ? 6 : 8) * s) {
                    Image(systemName: mark.symbol)
                        .font(.system(size: (split ? 15 : 17) * s, weight: .bold))
                    Text(mark.title.uppercased())
                        .font(Font(LabelFont.room((split ? 18 : 20) * s)))
                        .tracking((split ? 1.2 : 2) * s)
                    if !split {
                        Text(mark.note)
                            .font(Font(LabelFont.caption(9.5 * s)))
                            .tracking(0.8 * s)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black, in: RoundedRectangle(cornerRadius: 8 * s, style: .continuous))
    }
}

/// A finished label, exactly as it prints.
public struct PrintedLabel: View {
    var box: Box
    var scale: CGFloat

    public init(box: Box, scale: CGFloat = 1) {
        self.box = box
        self.scale = scale
    }

    public var body: some View {
        let s = scale
        let fit = LabelSpec.fitContents(for: box)

        LabelFace(number: box.number, handling: box.handling, bandFilled: !box.roomName.isEmpty, scale: s) {
            Text(box.roomName)
                .font(Font(LabelFont.room(LabelSpec.roomFontSize(for: box.roomName) * s)))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, LabelSpec.bandTextInset * s)
        } contents: {
            LabelContents(fit: fit, scale: s)
        }
        .background(.white)
    }
}

/// The contents list as it prints: one or two columns, ending with
/// "+ N more" if some didn't fit.
public struct LabelContents: View {
    var fit: LabelSpec.ContentsFit
    var scale: CGFloat

    public init(fit: LabelSpec.ContentsFit, scale: CGFloat) {
        self.fit = fit
        self.scale = scale
    }

    public var body: some View {
        let s = scale
        let width = fit.columns.count > 1 ? LabelSpec.columnWidth : LabelSpec.innerWidth

        HStack(alignment: .top, spacing: LabelSpec.columnGap * s) {
            ForEach(Array(fit.columns.enumerated()), id: \.offset) { index, column in
                VStack(alignment: .leading, spacing: fit.paragraphSpacing * s) {
                    ForEach(Array(column.enumerated()), id: \.offset) { _, item in
                        Text(item)
                            .font(Font(LabelFont.item(fit.fontSize * s)))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if fit.hidden > 0, index == fit.columns.count - 1 {
                        Text(LabelSpec.moreLine(fit.hidden))
                            .font(Font(LabelFont.caption(fit.fontSize * s)))
                    }
                }
                .frame(width: width * s, alignment: .leading)
            }
        }
    }
}
