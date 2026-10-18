import Foundation

/// 電池健康度歷史紀錄與應用程式資料持久化管理（統一存放於 ~/Library/Application Support/BatteryLogger/）
public enum HealthHistoryStore {
    public static let retentionDays: Int = 90

    public static var historyFileURL: URL? {
        try? CSVSessionLogger.appSupportDirectory().appendingPathComponent("health_history.json")
    }

    public static func load() -> [BatteryDailyHealthRecord] {
        guard let url = historyFileURL,
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([BatteryDailyHealthRecord].self, from: data) else {
            return []
        }
        return list
    }

    public static func pruneExpiredRecords(
        _ records: [BatteryDailyHealthRecord],
        referenceDate: Date = Date(),
        maxDays: Int = retentionDays
    ) -> [BatteryDailyHealthRecord] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let cutoff = referenceDate.addingTimeInterval(-Double(maxDays) * 86400.0)
        let filtered = records.filter { rec in
            guard let d = formatter.date(from: rec.date) else { return true }
            return d >= cutoff
        }
        return filtered.count > maxDays ? Array(filtered.suffix(maxDays)) : filtered
    }

    @discardableResult
    public static func recordDailySample(
        snapshot: BatterySnapshot,
        existing: [BatteryDailyHealthRecord],
        maxDays: Int = retentionDays
    ) -> [BatteryDailyHealthRecord] {
        recordSample(snapshot: snapshot, existing: existing, maxDays: maxDays)
    }

    @discardableResult
    public static func recordSample(
        snapshot: BatterySnapshot,
        existing: [BatteryDailyHealthRecord],
        maxDays: Int = retentionDays
    ) -> [BatteryDailyHealthRecord] {
        guard let health = snapshot.healthPercent,
              let full = snapshot.fullCapacity,
              let design = snapshot.designCapacity,
              let cycles = snapshot.cycles else {
            return existing
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: Date())

        var list = existing
        let entry = BatteryDailyHealthRecord(
            date: todayStr,
            percent: snapshot.percent ?? 0,
            health: health,
            fullCapacity: full,
            designCapacity: design,
            cycles: cycles,
            maxMvDiff: snapshot.cellImbalanceMv,
            temperature: snapshot.temperature
        )

        if let idx = list.firstIndex(where: { $0.date == todayStr }) {
            list[idx] = entry
        } else {
            list.append(entry)
        }

        list = pruneExpiredRecords(list, referenceDate: Date(), maxDays: maxDays)

        if let url = historyFileURL, let data = try? JSONEncoder().encode(list) {
            try? data.write(to: url, options: .atomic)
        }
        return list
    }

    /// 清除 `~/Library/Application Support/BatteryLogger/` 下所有歷史紀錄與 CSV 日誌
    public static func clearAllAppData() throws {
        let dir = try CSVSessionLogger.appSupportDirectory()
        let items = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        for item in items {
            try? FileManager.default.removeItem(at: item)
        }
        AppLogger.storage.info("Cleared all persisted data in \(dir.path, privacy: .public)")
    }
}
