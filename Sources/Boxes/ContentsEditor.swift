import AppKit
import BoxesKit
import SwiftUI

/// The contents list, typed straight onto the label. A bare text view with no
/// insets, so the words sit exactly where they'll print.
struct ContentsEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var paragraphSpacing: CGFloat
    /// Bump to put the cursor here.
    var focusRequest: Int
    /// Shift-Tab: back up to the room.
    var onPrevious: () -> Void
    /// Whether the cursor is in here.
    @Binding var isEditing: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, focusRequest: focusRequest, onPrevious: onPrevious)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = FocusReportingTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        scrollView.documentView = textView

        let isEditing = $isEditing
        textView.onFocusChange = { focused in
            DispatchQueue.main.async { isEditing.wrappedValue = focused }
        }
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        // Red squiggles have no place on a label.
        textView.isContinuousSpellCheckingEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.insertionPointColor = .black
        textView.setAccessibilityLabel("What's inside")
        textView.string = text
        context.coordinator.style(textView, fontSize: fontSize, paragraphSpacing: paragraphSpacing, force: true)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.text = $text
        coordinator.onPrevious = onPrevious
        guard let textView = scrollView.documentView as? NSTextView else { return }

        var force = false
        if textView.string != text {
            textView.string = text
            force = true
        }
        coordinator.style(textView, fontSize: fontSize, paragraphSpacing: paragraphSpacing, force: force)

        if coordinator.focusRequest != focusRequest {
            coordinator.focusRequest = focusRequest
            DispatchQueue.main.async {
                guard let window = textView.window else { return }
                window.makeFirstResponder(textView)
                textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var focusRequest: Int
        var onPrevious: () -> Void
        private var styledSize: CGFloat = 0
        private var styledSpacing: CGFloat = 0

        init(text: Binding<String>, focusRequest: Int, onPrevious: @escaping () -> Void) {
            self.text = text
            self.focusRequest = focusRequest
            self.onPrevious = onPrevious
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                textView.window?.selectNextKeyView(nil)
            case #selector(NSResponder.insertBacktab(_:)):
                onPrevious()
            case #selector(NSResponder.cancelOperation(_:)):
                textView.window?.makeFirstResponder(nil)
            default:
                return false
            }
            return true
        }

        /// The type shrinks as the list grows, so it always fits the label.
        func style(_ textView: NSTextView, fontSize: CGFloat, paragraphSpacing: CGFloat, force: Bool) {
            guard force || fontSize != styledSize || paragraphSpacing != styledSpacing else { return }
            styledSize = fontSize
            styledSpacing = paragraphSpacing

            let paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacing = paragraphSpacing
            let attributes: [NSAttributedString.Key: Any] = [
                .font: LabelFont.item(fontSize),
                .foregroundColor: NSColor.black,
                .paragraphStyle: paragraph,
            ]
            textView.defaultParagraphStyle = paragraph
            textView.typingAttributes = attributes
            if let storage = textView.textStorage, storage.length > 0 {
                storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
            }
        }
    }
}

/// Says when it gains or loses the cursor, which a text view otherwise only
/// reports once you start typing.
final class FocusReportingTextView: NSTextView {
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange?(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange?(false) }
        return resigned
    }
}
