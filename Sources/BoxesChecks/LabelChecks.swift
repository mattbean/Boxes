import AppKit
import PDFKit
@testable import BoxesKit

let labelChecks: [Check] = [
    ("a short list gets big type in one column", {
        let fit = LabelSpec.fitContents(["Blender", "Pots & pans", "Spices"], handlingBand: false)
        expect(fit.fontSize == 17 && fit.columns.count == 1 && fit.isPlainList, "\(fit)")
    }),

    ("type shrinks as the list grows", {
        let sizes = [4, 8, 12].map { count in
            LabelSpec.fitContents((1...count).map { "Thing \($0)" }, handlingBand: false).fontSize
        }
        expect(sizes == sizes.sorted(by: >), "\(sizes)")
    }),

    ("a long list uses two balanced columns", {
        let items = (1...24).map { "Sweater \($0)" }
        let fit = LabelSpec.fitContents(items, handlingBand: false)
        expect(fit.columns.count == 2 && fit.hidden == 0, "\(fit)")
        expect(fit.columns.flatMap { $0 } == items)
        expect(abs(fit.columns[0].count - fit.columns[1].count) <= 1, "\(fit.columns.map(\.count))")
    }),

    ("a list that can't fit says how many are missing", {
        let items = (1...80).map { "Book \($0)" }
        let fit = LabelSpec.fitContents(items, handlingBand: true)
        expect(fit.hidden > 0 && fit.shown + fit.hidden == items.count, "\(fit.shown) + \(fit.hidden)")
        expect(fit.columns.flatMap { $0 } == Array(items.prefix(fit.shown)))
    }),

    ("a FRAGILE or HEAVY band leaves less room, but still plenty", {
        expect(LabelSpec.contentsHeight(handlingBand: true) < LabelSpec.contentsHeight(handlingBand: false))
        expect(LabelSpec.contentsHeight(handlingBand: true) > 100)
    }),

    ("fragile and heavy share one band", {
        let items = (1...20).map { "Plate \($0)" }
        let fragile = Box(number: 1, contents: items.joined(separator: "\n"), fragile: true)
        var both = fragile
        both.heavy = true
        expect(both.handling == [.fragile, .heavy], "\(both.handling)")
        expect(LabelSpec.fitContents(for: both) == LabelSpec.fitContents(for: fragile), "both costs no more room than one")
        expect(LabelSpec.fitContents(for: Box(number: 2, contents: "Plate", heavy: true)).fontSize == 17)
    }),

    ("long room names shrink to fit the band", {
        expect(LabelSpec.roomFontSize(for: "Den") == 44)
        expect(LabelSpec.roomFontSize(for: "Upstairs Guest Bathroom") < 30)
    }),

    ("the PDF has one 4×6 page per box", {
        let boxes = [
            Box(number: 1, room: "Kitchen", contents: "Blender"),
            Box(number: 2, room: "", contents: "", fragile: true),
            Box(number: 3, room: "Garage", contents: "Tools", fragile: true, heavy: true),
        ]
        let data = LabelPrinting.pdf(for: boxes)
        let document = try require(PDFDocument(data: data))
        expect(document.pageCount == 3)
        let bounds = try require(document.page(at: 0)).bounds(for: .mediaBox)
        expect(bounds.size == CGSize(width: 288, height: 432), "\(bounds)")
    }),

    ("extra copies come out together, box by box", {
        let boxes = [Box(number: 7, room: "Kitchen", contents: "Mugs"), Box(number: 8, room: "Office", contents: "Lamp")]
        let document = try require(PDFDocument(data: LabelPrinting.pdf(for: boxes, copies: 2)))
        expect(document.pageCount == 4, "\(document.pageCount) pages")
        func look(_ index: Int) -> Data? {
            document.page(at: index)?.thumbnail(of: CGSize(width: 144, height: 216), for: .mediaBox).tiffRepresentation
        }
        expect(look(0) == look(1), "box 7's two labels match")
        expect(look(2) == look(3), "box 8's two labels match")
        expect(look(1) != look(2), "box 7's labels come before box 8's")
    }),

    ("labels print as vector type, never a blurry bitmap", {
        let data = LabelPrinting.pdf(for: [
            Box(number: 12, room: "Kitchen", contents: "Blender", fragile: true),
            Box(number: 13, room: "Office", contents: "Books", heavy: true),
        ])
        let pdf = String(decoding: data, as: UTF8.self)
        expect(pdf.contains("/Font"), "no fonts in the PDF")
        expect(!pdf.contains("/Image"), "the PDF contains a bitmap")
    }),

    ("Zebras are picked over other printers", {
        expect(LabelPrinting.likelyLabelPrinter(in: ["Canon TS3500 series", "Zebra ZP 450"]) == "Zebra ZP 450")
        expect(LabelPrinting.likelyLabelPrinter(in: ["Office Laser", "ZTC ZP 450-200dpi"]) == "ZTC ZP 450-200dpi")
        expect(LabelPrinting.likelyLabelPrinter(in: ["Canon TS3500 series"]) == nil)
    }),
]
