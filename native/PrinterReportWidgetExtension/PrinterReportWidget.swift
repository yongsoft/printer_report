import Foundation
import SwiftUI
import WidgetKit

struct PrinterData {
    var printerIP: String
    var totalPages: Double
    var totalDays: Int
    var activeDays: Int
    var avgDaily: Double
    var busiestPages: Double
    var lastRecordedAt: String
    var updated: Date?
    var ok: Bool
    var todayDate: String = ""
    var todayPages: Double = 0
    var monthDate: String = ""
    var monthPages: Double = 0
}

extension PrinterData {
    static let placeholder = PrinterData(
        printerIP: "10.1.1.6",
        totalPages: 15338,
        totalDays: 685,
        activeDays: 381,
        avgDaily: 7.2,
        busiestPages: 300,
        lastRecordedAt: "2026-12-31 18:30:00",
        updated: Date(),
        ok: true,
        todayDate: "2026-12-31",
        todayPages: 0,
        monthDate: "2026-12",
        monthPages: 319
    )

    static let empty = PrinterData(
        printerIP: "",
        totalPages: 0,
        totalDays: 0,
        activeDays: 0,
        avgDaily: 0,
        busiestPages: 0,
        lastRecordedAt: "",
        updated: nil,
        ok: false
    )
}

enum PrinterLoader {
    static func load(completion: @escaping (PrinterData) -> Void) {
        guard let url = URL(string: "http://127.0.0.1:8203/api/summary") else {
            completion(.empty)
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  obj["error"] == nil else {
                completion(.empty)
                return
            }
            completion(parse(obj))
        }.resume()
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let d = value as? Double { return d }
        return nil
    }

    private static func integer(_ value: Any?) -> Int? {
        if let n = value as? NSNumber { return n.intValue }
        if let i = value as? Int { return i }
        return nil
    }

    private static func parse(_ obj: [String: Any]) -> PrinterData {
        let busiest = obj["busiest_day"] as? [String: Any] ?? [:]

        return PrinterData(
            printerIP: obj["printer_ip"] as? String ?? "",
            totalPages: number(obj["total_pages"]) ?? 0,
            totalDays: integer(obj["total_days"]) ?? 0,
            activeDays: integer(obj["active_days"]) ?? 0,
            avgDaily: number(obj["avg_daily"]) ?? 0,
            busiestPages: number(busiest["pages"]) ?? 0,
            lastRecordedAt: obj["last_recorded_at"] as? String ?? "",
            updated: Date(),
            ok: true,
            todayDate: obj["today_date"] as? String ?? "",
            todayPages: number(obj["today_pages"]) ?? 0,
            monthDate: obj["month_date"] as? String ?? "",
            monthPages: number(obj["month_pages"]) ?? 0
        )
    }
}

private let prTextColor = Color(red: 0.91, green: 0.93, blue: 1.0)
private let prMutedColor = Color(red: 0.55, green: 0.61, blue: 0.77)
private let prBlueColor = Color(red: 0.376, green: 0.647, blue: 0.98)
private let prGreenColor = Color(red: 0.204, green: 0.827, blue: 0.6)
private let prAmberColor = Color(red: 0.984, green: 0.749, blue: 0.141)
private let prPurpleColor = Color(red: 0.545, green: 0.482, blue: 0.996)
private let prRedColor = Color(red: 0.973, green: 0.443, blue: 0.443)

private func prFormatInt(_ value: Double) -> String {
    let n = Int(value.rounded())
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = ","
    formatter.usesGroupingSeparator = true
    return formatter.string(from: NSNumber(value: n)) ?? String(n)
}

private func prShortDate(_ value: String) -> String {
    if value.count >= 10 {
        return String(value.suffix(5))
    }
    return value
}

private func prShortUpdated(_ data: PrinterData) -> String {
    let raw = data.lastRecordedAt
    if raw.count >= 16 {
        let start = raw.index(raw.startIndex, offsetBy: 5)
        let end = raw.index(raw.startIndex, offsetBy: 16)
        return String(raw[start..<end])
    }
    if !data.todayDate.isEmpty {
        return prShortDate(data.todayDate)
    }
    return "--"
}

private func prDaysInMonth(_ month: String) -> Double {
    let parts = month.split(separator: "-")
    if parts.count == 2,
       let year = Int(parts[0]),
       let monthNumber = Int(parts[1]),
       let date = Calendar.current.date(from: DateComponents(year: year, month: monthNumber, day: 1)),
       let range = Calendar.current.range(of: .day, in: .month, for: date) {
        return Double(range.count)
    }
    return 30
}

struct PrinterEntry: TimelineEntry {
    let date: Date
    let data: PrinterData
}

struct PrinterProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrinterEntry {
        PrinterEntry(date: Date(), data: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (PrinterEntry) -> Void) {
        if context.isPreview {
            completion(PrinterEntry(date: Date(), data: .placeholder))
            return
        }
        PrinterLoader.load { data in
            completion(PrinterEntry(date: Date(), data: data))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrinterEntry>) -> Void) {
        PrinterLoader.load { data in
            let now = Date()
            let entry = PrinterEntry(date: now, data: data)
            // Fallback only: the local API server actively reloads the widget
            // when today's SNMP reading changes (see WidgetReloader). Keep the
            // scheduled refresh sparse to stay well inside WidgetKit's budget.
            let refresh = now.addingTimeInterval(30 * 60)
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }
}

struct PrinterMetricTile: View {
    let label: String
    let value: String
    let sub: String
    let progress: Double
    let color: Color
    var valueSize: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(prMutedColor)
                .lineLimit(1)
            Text(value)
                .font(.system(size: valueSize, weight: .bold, design: .monospaced))
                .foregroundStyle(prTextColor)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(sub)
                .font(.system(size: 8.5, design: .monospaced))
                .foregroundStyle(prMutedColor)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Spacer(minLength: 0)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
                    Capsule()
                        .fill(color)
                        .frame(width: max(0, min(1, progress)) * geo.size.width)
                }
            }
            .frame(height: 3)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(prBlueColor.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(prBlueColor.opacity(0.14), lineWidth: 1)
        )
    }
}

struct PrinterWidgetView: View {
    var entry: PrinterEntry

    var body: some View {
        let data = entry.data
        let activeProgress = data.totalDays > 0 ? Double(data.activeDays) / Double(data.totalDays) : 0
        let todayProgress = data.busiestPages > 0 ? data.todayPages / data.busiestPages : 0
        let monthReference = data.avgDaily * prDaysInMonth(data.monthDate)
        let monthProgress = monthReference > 0 ? data.monthPages / monthReference : 0

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Printer Report")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(prTextColor)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle()
                        .fill(data.ok ? prGreenColor : prRedColor)
                        .frame(width: 5, height: 5)
                    Text(data.ok ? "更新 " + prShortUpdated(data) : "离线")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(data.ok ? prMutedColor : prRedColor)
                }
                .lineLimit(1)
            }

            HStack(spacing: 8) {
                PrinterMetricTile(
                    label: "累计页数",
                    value: prFormatInt(data.totalPages),
                    sub: "活跃 \(data.activeDays)/\(data.totalDays) 天",
                    progress: activeProgress,
                    color: prBlueColor,
                    valueSize: 17
                )
                PrinterMetricTile(
                    label: "今天",
                    value: prFormatInt(data.todayPages) + " 页",
                    sub: prShortDate(data.todayDate),
                    progress: todayProgress,
                    color: prGreenColor,
                    valueSize: 15
                )
                PrinterMetricTile(
                    label: "本月累计",
                    value: prFormatInt(data.monthPages) + " 页",
                    sub: data.monthDate,
                    progress: monthProgress,
                    color: prAmberColor,
                    valueSize: 15
                )
            }
            .frame(maxHeight: .infinity)
        }
        .padding(16)
    }
}

struct PrinterWidgetBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 46.0 / 255.0),
                Color(red: 11.0 / 255.0, green: 17.0 / 255.0, blue: 34.0 / 255.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct PrinterReportWidget: Widget {
    let kind = "PrinterReportWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrinterProvider()) { entry in
            PrinterWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    PrinterWidgetBackground()
                }
        }
        .configurationDisplayName("Printer Report")
        .description("打印机累计页数、今天与本月累计页数")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

#if !WIDGET_SNAPSHOT
@main
struct PrinterReportWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrinterReportWidget()
    }
}
#endif
