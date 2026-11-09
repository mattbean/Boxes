import AppKit
import SwiftUI

/// The one-time printer setup, in plain words.
struct PrinterHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Set up your Zebra")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Text("You only do this once. After that, every label is one click.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                Step(number: 1, text: "Plug in the Zebra ZP 450, load the 4 × 6 labels, and turn it on.")
                Step(number: 2, text: "Open Printers & Scanners and click **Add Printer, Scanner, or Fax…**")
                Step(number: 3, text: "Pick the Zebra. Next to **Use**, choose **Select Software…**, then **Zebra EPL2 Label Printer**.")
                Step(number: 4, text: "Click **Add** and come back here. Boxes finds it on its own and always prints at 4 × 6.")
            }

            Text("Labels blank or garbled? Remove the printer and add it again with **Zebra ZPL Label Printer** instead.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Open Printers & Scanners") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Print-Scan-Settings.extension")!)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 480)
    }
}

private struct Step: View {
    var number: Int
    var text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(String(number))
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.onInk)
                .frame(width: 22, height: 22)
                .background(Theme.ink, in: Circle())
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
