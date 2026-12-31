import AppKit
import SwiftUI

/// Renders the real widget view (`PrinterWidgetView`) offscreen to a PNG for
/// the README screenshots, without needing a screen-recording permission or
/// touching the desktop. Built by `native/render_widget_snapshot.sh`.
@main
struct WidgetSnapshotRenderer {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        let outputPath = args.count > 1 ? args[1] : "widget-dark.png"
        let scale = args.count > 2 ? (Double(args[2]) ?? 3.0) : 3.0

        // Representative data so the screenshot shows all three counters at work.
        let data = PrinterData(
            printerIP: "10.1.1.6",
            totalPages: 15341,
            totalDays: 685,
            activeDays: 382,
            avgDaily: 7.2,
            busiestPages: 300,
            lastRecordedAt: "2026-12-31 15:42:10",
            updated: Date(),
            ok: true,
            todayDate: "2026-12-31",
            todayPages: 3,
            monthDate: "2026-12",
            monthPages: 322
        )
        let entry = PrinterEntry(date: Date(), data: data)

        // Geometry of the macOS systemMedium widget slot.
        let width: CGFloat = 344
        let height: CGFloat = 164
        let cornerRadius: CGFloat = 27.88

        let content = PrinterWidgetView(entry: entry)
            .frame(width: width, height: height)
            .background(PrinterWidgetBackground())
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        renderer.isOpaque = false
        guard let cgImage = renderer.cgImage else {
            fatalError("ImageRenderer produced no image")
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            fatalError("PNG encoding failed")
        }
        let url = URL(fileURLWithPath: outputPath)
        try! png.write(to: url)
        print("wrote \(outputPath) (\(cgImage.width)x\(cgImage.height))")
    }
}
