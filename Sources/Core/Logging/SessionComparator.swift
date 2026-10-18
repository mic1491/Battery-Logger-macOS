import Foundation

/// CSV 電池測試時段比較器（純核心邏輯，支援單元測試）
public enum SessionComparator {
    public static func summarizeCSV(at url: URL) throws -> LogSummary {
        let contents = try String(contentsOf: url, encoding: .utf8)
        return try summarizeCSV(contents: contents, filename: url.lastPathComponent)
    }

    public static func summarizeCSV(contents: String, filename: String = "session.csv") throws -> LogSummary {
        let lines = contents.split(whereSeparator: \.isNewline).map(String.init)
        guard let headerLine = lines.first else {
            throw NSError(domain: "BatteryLogger", code: 1, userInfo: [NSLocalizedDescriptionKey: "CSV 是空的"])
        }
        let header = CSVSessionLogger.parseCSVLine(headerLine)
        let indices = Dictionary(uniqueKeysWithValues: header.enumerated().map { ($1, $0) })

        func value(_ row: [String], _ key: String) -> String? {
            guard let i = indices[key], i < row.count, !row[i].isEmpty else { return nil }
            return row[i]
        }

        let formatter = ISO8601DateFormatter()
        var records: [(row: [String], date: Date)] = []
        var sleepStart: Date?
        var sleepSeconds: TimeInterval = 0

        for line in lines.dropFirst() {
            let row = CSVSessionLogger.parseCSVLine(line)
            guard let stamp = value(row, "timestamp"), let date = formatter.date(from: stamp) else { continue }
            records.append((row, date))
            if value(row, "event") == "sleep" {
                sleepStart = date
            }
            if value(row, "event") == "wake", let start = sleepStart {
                sleepSeconds += max(0, date.timeIntervalSince(start))
                sleepStart = nil
            }
        }

        guard let first = records.first, let last = records.last else {
            throw NSError(domain: "BatteryLogger", code: 2, userInfo: [NSLocalizedDescriptionKey: "找不到可用的電池取樣資料"])
        }

        let firstCumulative = value(first.row, "cumulative_discharge_Wh").flatMap(Double.init)
        let lastCumulative = value(last.row, "cumulative_discharge_Wh").flatMap(Double.init)
        let wh = (firstCumulative != nil && lastCumulative != nil) ? max(0, lastCumulative! - firstCumulative!) : nil

        return LogSummary(
            path: filename,
            model: value(first.row, "model") ?? "未知 Mac",
            macOS: value(first.row, "macOS") ?? "未知 macOS",
            start: first.date,
            end: last.date,
            startPercent: value(first.row, "battery_percent").flatMap(Int.init),
            endPercent: value(last.row, "battery_percent").flatMap(Int.init),
            startCapacity: value(first.row, "capacity_mAh").flatMap(Int.init),
            endCapacity: value(last.row, "capacity_mAh").flatMap(Int.init),
            awakeWh: wh,
            sleepSeconds: sleepSeconds
        )
    }

    public static func comparisonText(_ a: LogSummary, _ b: LogSummary) -> String {
        func duration(_ interval: TimeInterval) -> String {
            let minutes = Int(interval / 60)
            return "\(minutes / 60) 小時 \(minutes % 60) 分"
        }
        func summary(_ item: LogSummary) -> String {
            let pctDrop: String = if let start = item.startPercent, let end = item.endPercent { "\(start - end)%" } else { "—" }
            let capacityDrop: String = if let start = item.startCapacity, let end = item.endCapacity { "\(start - end) mAh" } else { "—" }
            let wh = item.awakeWh.map { String(format: "%.3f Wh（清醒期間估算）", $0) } ?? "舊格式記錄，無 Wh 欄位"
            return "\(item.macOS) · \(item.model)\n\(item.start.formatted(date: .numeric, time: .shortened)) – \(item.end.formatted(date: .numeric, time: .shortened))（\(duration(item.end.timeIntervalSince(item.start)))）\n電量下降：\(pctDrop)　容量下降：\(capacityDrop)\n\(wh)　合蓋睡眠：\(duration(item.sleepSeconds))"
        }
        return "記錄 A：\n\(summary(a))\n\n記錄 B：\n\(summary(b))\n\n比較提示：Wh 是 app 在 Mac 清醒且取樣連續時的放電估算；合蓋睡眠的消耗請以睡前、喚醒後容量差為主。盡量讓兩次測試時長、起始電量、亮度、網路與背景程式一致。"
    }
}
