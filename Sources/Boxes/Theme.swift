import AppKit
import SwiftUI

/// The stage is a piece of cardboard; the label sits on it like a sticker.
enum Theme {
    static let kraftTop = Color.adaptive(light: 0xDCC7A4, dark: 0x3D3229)
    static let kraftBottom = Color.adaptive(light: 0xCDB38C, dark: 0x2F2620)
    /// Label black on light cardboard, flipped on dark.
    static let ink = Color.adaptive(light: 0x16130F, dark: 0xF6F1E8)
    static let onInk = Color.adaptive(light: 0xFFFFFF, dark: 0x16130F)
    static let chipFill = Color.adaptive(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.55, darkAlpha: 0.12)
    static let chipText = Color.adaptive(light: 0x2B2219, dark: 0xF6F1E8)
    static let quietText = Color.adaptive(light: 0x5C4C38, dark: 0xC9BBA6)
    static let unprinted = Color.orange
    /// Find's search field, sitting on the cardboard.
    static let field = Color.adaptive(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.85, darkAlpha: 0.1)
    /// Highlighter yellow, for what a search found.
    static let highlight = Color(nsColor: NSColor(hex: 0xFFD84D))
}

extension Color {
    static func adaptive(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// A rounded pill, filled black when chosen, like the band on the label.
struct ChipStyle: ButtonStyle {
    var isSelected = false
    /// A dotted outline, for "add another" rather than a choice.
    var isDashed = false

    func makeBody(configuration: Configuration) -> some View {
        ChipBody(label: configuration.label, isSelected: isSelected, isDashed: isDashed, isPressed: configuration.isPressed)
    }
}

struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
        }
        .buttonStyle(ChipStyle(isSelected: configuration.isOn))
    }
}

private struct ChipBody<Label: View>: View {
    var label: Label
    var isSelected: Bool
    var isDashed = false
    var isPressed: Bool
    @State private var isHovered = false

    var body: some View {
        label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Theme.onInk : Theme.chipText)
            .background {
                if isDashed {
                    Capsule()
                        .strokeBorder(Theme.chipText.opacity(isHovered ? 0.7 : 0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                } else {
                    Capsule().fill(isSelected ? Theme.ink : Theme.chipFill)
                        .brightness(isHovered && !isSelected ? 0.04 : 0)
                }
            }
            .contentShape(Capsule())
            .scaleEffect(isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: isPressed)
            .animation(.snappy(duration: 0.2), value: isSelected)
            .onHover { isHovered = $0 }
    }
}

/// The one big button on the stage.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .padding(.horizontal, 22)
            .frame(height: 42)
            .foregroundStyle(Theme.onInk)
            .background(Theme.ink, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
