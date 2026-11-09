import AppKit

/// The geometry of a 4×6 in shipping label, in points (72 per inch). The screen
/// draws it larger; the printer gets exactly this.
public nonisolated enum LabelSpec {
    public static let size = CGSize(width: 288, height: 432)

    public static let margin: CGFloat = 12
    public static let bandHeight: CGFloat = 76
    public static let bandRadius: CGFloat = 10
    public static let bandTextInset: CGFloat = 14
    public static let captionHeight: CGFloat = 16
    public static let numberHeight: CGFloat = 100
    public static let ruleHeight: CGFloat = 3
    /// The FRAGILE / HEAVY band along the bottom.
    public static let handlingHeight: CGFloat = 40
    public static let gap: CGFloat = 10

    public static var innerWidth: CGFloat { size.width - margin * 2 }

    /// Room left for the contents. Fragile and Heavy share one band, so either
    /// or both costs the same.
    public static func contentsHeight(handlingBand: Bool) -> CGFloat {
        let fixed = margin * 2 + bandHeight + gap + captionHeight + numberHeight + gap / 2 + ruleHeight + gap
        return size.height - fixed - (handlingBand ? gap + handlingHeight : 0)
    }

    // MARK: Fitting text

    /// Biggest room type that fits across the band on one line.
    public static func roomFontSize(for room: String) -> CGFloat {
        let width = innerWidth - bandTextInset * 2
        for size in stride(from: CGFloat(44), through: 18, by: -1)
        where textWidth(room, LabelFont.room(size)) <= width {
            return size
        }
        return 18
    }

    public static func numberFontSize(for number: Int) -> CGFloat {
        for size in stride(from: CGFloat(104), through: 40, by: -2)
        where textWidth(String(number), LabelFont.number(size)) <= innerWidth {
            return size
        }
        return 40
    }

    public struct ContentsFit: Equatable, Sendable {
        public var fontSize: CGFloat
        /// One column for a short list, two when that lets more fit.
        public var columns: [[String]]
        /// Items that don't fit even at the smallest size; printed as "+ N more".
        public var hidden: Int

        public var shown: Int { columns.reduce(0) { $0 + $1.count } }
        public var paragraphSpacing: CGFloat { LabelSpec.paragraphSpacing(for: fontSize) }
        /// A plain one-column list, which looks the same while you type it.
        public var isPlainList: Bool { columns.count <= 1 && hidden == 0 }
    }

    public static let columnGap: CGFloat = 14
    public static var columnWidth: CGFloat { (innerWidth - columnGap) / 2 }
    static let largestItemSize: CGFloat = 17
    static let smallestItemSize: CGFloat = 10

    /// Lays out the contents as large as they'll go: one column of big friendly
    /// type for a few things, two columns for a long list, and an honest
    /// "+ N more" only when even that runs out of room.
    public static func fitContents(for box: Box) -> ContentsFit {
        fitContents(box.items, handlingBand: !box.handling.isEmpty)
    }

    public static func fitContents(_ items: [String], handlingBand: Bool) -> ContentsFit {
        let available = contentsHeight(handlingBand: handlingBand)
        guard items.count > 1 else {
            return ContentsFit(fontSize: largestItemSize, columns: items.isEmpty ? [] : [items], hidden: 0)
        }
        func oneColumn(from largest: CGFloat, to smallest: CGFloat) -> ContentsFit? {
            for size in stride(from: largest, through: smallest, by: -0.5)
            where stackHeight(items, size: size, width: innerWidth) <= available {
                return ContentsFit(fontSize: size, columns: [items], hidden: 0)
            }
            return nil
        }
        if let fit = oneColumn(from: largestItemSize, to: 13) {
            return fit
        }
        for size in stride(from: CGFloat(15), through: smallestItemSize, by: -0.5) {
            if let split = balancedSplit(items, size: size, available: available) {
                return ContentsFit(fontSize: size, columns: [Array(items[..<split]), Array(items[split...])], hidden: 0)
            }
        }
        if let fit = oneColumn(from: 12.5, to: smallestItemSize) {
            return fit
        }
        return overflowingFit(items, available: available)
    }

    public static func moreLine(_ count: Int) -> String {
        "+ \(count) more"
    }

    static func paragraphSpacing(for fontSize: CGFloat) -> CGFloat {
        fontSize * (fontSize >= 14 ? 0.3 : 0.18)
    }

    /// Where to break a list into two columns of about equal height, if it fits at all.
    private static func balancedSplit(_ items: [String], size: CGFloat, available: CGFloat) -> Int? {
        var best: (split: Int, tallest: CGFloat)?
        for split in 1..<items.count {
            let tallest = max(
                stackHeight(items[..<split], size: size, width: columnWidth),
                stackHeight(items[split...], size: size, width: columnWidth)
            )
            if tallest <= available, tallest < best?.tallest ?? .infinity {
                best = (split, tallest)
            }
        }
        return best?.split
    }

    /// Fills both columns at the smallest size, leaving room to say how many are missing.
    private static func overflowingFit(_ items: [String], available: CGFloat) -> ContentsFit {
        let size = smallestItemSize
        var left = 0
        while left < items.count, stackHeight(items[...left], size: size, width: columnWidth) <= available {
            left += 1
        }
        var right = left
        while right < items.count,
              stackHeight(items[left...right] + [moreLine(items.count - right - 1)], size: size, width: columnWidth) <= available {
            right += 1
        }
        let columns = [Array(items[..<left]), Array(items[left..<right])].filter { !$0.isEmpty }
        return ContentsFit(fontSize: size, columns: columns, hidden: items.count - right)
    }

    /// Height of items laid out one per paragraph, wrapping long ones.
    static func stackHeight(_ items: some Collection<String>, size: CGFloat, width: CGFloat) -> CGFloat {
        guard !items.isEmpty else { return 0 }
        let font = LabelFont.item(size)
        let lines = items.reduce(CGFloat(0)) { total, item in
            let bounds = (item as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font]
            )
            return total + ceil(bounds.height)
        }
        // A little slack so a different text renderer never clips the last line.
        return (lines + paragraphSpacing(for: size) * CGFloat(items.count - 1)) * 1.03
    }

    private static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}

/// The label's typefaces: SF Rounded, heavy enough to survive a thermal print head.
public nonisolated enum LabelFont {
    public static func room(_ size: CGFloat) -> NSFont { rounded(size, .black) }
    public static func number(_ size: CGFloat) -> NSFont { rounded(size, .heavy) }
    public static func item(_ size: CGFloat) -> NSFont { rounded(size, .semibold) }
    public static func caption(_ size: CGFloat) -> NSFont { rounded(size, .bold) }

    public static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
        return NSFont(descriptor: descriptor, size: size) ?? font
    }
}
