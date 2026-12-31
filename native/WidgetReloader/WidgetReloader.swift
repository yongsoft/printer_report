import Foundation
import WidgetKit

/// Small helper bundled inside PrinterReport.app. The local API server runs it
/// whenever today's SNMP reading changes so the desktop widget refreshes right
/// away instead of waiting for WidgetKit's timeline schedule.
@main
struct WidgetReloader {
    static func main() {
        WidgetCenter.shared.reloadTimelines(ofKind: "PrinterReportWidget")
        // Give WidgetKit a moment to deliver the reload request before exiting.
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    }
}
