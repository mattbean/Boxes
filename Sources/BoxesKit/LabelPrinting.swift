import AppKit
import PDFKit
import SwiftUI

/// Turns boxes into 4×6 pages and sends them to a printer.
public enum LabelPrinting {
    /// The most labels per box anyone needs: top, two sides, and a spare.
    public static let copiesRange = 1...4

    /// A PDF with 4×6 in pages, `copies` in a row for each box, so a box's labels
    /// come out together. Vector all the way down, so it stays sharp at whatever
    /// resolution the printer rasterizes it.
    public static func pdf(for boxes: [Box], copies: Int = 1) -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: LabelSpec.size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else { return Data() }

        for box in boxes {
            let renderer = ImageRenderer(content: PrintedLabel(box: box))
            renderer.proposedSize = ProposedViewSize(LabelSpec.size)
            for _ in 0..<max(copies, 1) {
                renderer.render { _, draw in
                    context.beginPDFPage(nil)
                    draw(context)
                    context.endPDFPage()
                }
            }
        }
        context.closePDF()
        return data as Data
    }

    // MARK: Printers

    public static var printerNames: [String] {
        NSPrinter.printerNames
    }

    /// The first printer that looks like a label printer, Zebras first.
    public static func likelyLabelPrinter(in names: [String]) -> String? {
        let hints = ["zebra", "zp 450", "zp450", "zp-450", "zd4", "gk420", "2844", "eltron", "label", "thermal", "rollo"]
        for hint in hints {
            if let name = names.first(where: { $0.lowercased().contains(hint) }) {
                return name
            }
        }
        return nil
    }

    // MARK: Printing

    /// Prints `copies` labels per box. Returns false if nothing was printed (cancelled or failed).
    @discardableResult
    public static func print(_ boxes: [Box], copies: Int = 1, on printerName: String?, showingPanel: Bool) -> Bool {
        guard !boxes.isEmpty, let document = PDFDocument(data: pdf(for: boxes, copies: copies)) else { return false }

        let info = NSPrintInfo()
        if let printerName, let printer = NSPrinter(name: printerName) {
            info.printer = printer
        }
        info.orientation = .portrait
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        selectLabelPaper(in: info)

        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: false) else {
            return false
        }
        operation.jobTitle = (boxes.count == 1 ? "Box \(boxes[0].number)" : "\(boxes.count) box labels")
            + (copies > 1 ? " ×\(copies)" : "")
        operation.showsPrintPanel = showingPanel
        operation.showsProgressPanel = false
        return operation.run()
    }

    /// Picks the printer's own 4×6 paper. Label drivers often default to 4×5,
    /// which would quietly shrink every label, so this matters.
    static func selectLabelPaper(in info: NSPrintInfo) {
        info.paperSize = LabelSpec.size

        let session = PMPrintSession(info.pmPrintSession())
        var printer: PMPrinter?
        guard PMSessionGetCurrentPrinter(session, &printer) == noErr, let printer else { return }

        var unmanagedPapers: Unmanaged<CFArray>?
        guard PMPrinterGetPaperList(printer, &unmanagedPapers) == noErr,
              let papers = unmanagedPapers?.takeUnretainedValue()
        else { return }

        for index in 0..<CFArrayGetCount(papers) {
            guard let raw = CFArrayGetValueAtIndex(papers, index) else { continue }
            let paper: PMPaper = OpaquePointer(raw)
            var width = 0.0
            var height = 0.0
            PMPaperGetWidth(paper, &width)
            PMPaperGetHeight(paper, &height)
            guard abs(width - LabelSpec.size.width) < 2, abs(height - LabelSpec.size.height) < 2 else { continue }

            var format: PMPageFormat?
            guard PMCreatePageFormatWithPMPaper(&format, paper) == noErr, let format else { return }
            PMCopyPageFormat(format, PMPageFormat(info.pmPageFormat()))
            PMRelease(PMObject(format))
            info.updateFromPMPageFormat()
            return
        }
    }
}
