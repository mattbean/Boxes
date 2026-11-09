import AppKit
import SwiftUI

/// The room, typed straight into the label's band. Return or Tab moves on to
/// the contents, the way you'd fill in a form.
struct RoomField: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var textColor: NSColor
    var placeholder: String
    var placeholderColor: NSColor
    /// Bump to put the cursor here.
    var focusRequest: Int
    var onEndEditing: () -> Void
    var onNext: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.setAccessibilityLabel("Room")
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        if field.font != font {
            field.font = font
            (field.currentEditor() as? NSTextView)?.font = font
        }
        field.textColor = textColor
        (field.currentEditor() as? NSTextView)?.insertionPointColor = textColor

        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: font, .foregroundColor: placeholderColor, .paragraphStyle: centered,
        ])

        if context.coordinator.focusRequest != focusRequest {
            context.coordinator.focusRequest = focusRequest
            DispatchQueue.main.async {
                field.window?.makeFirstResponder(field)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: RoomField
        var focusRequest: Int

        init(_ parent: RoomField) {
            self.parent = parent
            self.focusRequest = parent.focusRequest
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            (field.currentEditor() as? NSTextView)?.insertionPointColor = parent.textColor
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.onEndEditing()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                parent.onNext()
            case #selector(NSResponder.cancelOperation(_:)):
                control.window?.makeFirstResponder(nil)
            default:
                return false
            }
            return true
        }
    }
}
