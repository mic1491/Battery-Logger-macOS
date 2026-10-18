import Foundation

/// CSV 電池取樣日誌記錄與檔案輪替管理（單檔 10 MB 上限、保留 90 天，統一存放於 ~/Library/Application Support/BatteryLogger/）
public final class CSVSessionLogger {
    public static let maxFileSizeBytes: UInt64 = 10 * 1024 * 1024 // 10 MB
    public static let retentionDays: Int = 90

    public static let csvHeader = "timestamp,model,macOS,build,battery_percent,capacity_mAh,full_capacity_mAh,voltage_mV,current_mA,discharge_W,cumulative_discharge_Wh,cycles,temperature_C,condition,external_power,charging,event,battery_power_W,cpu_temperature_C\n"

    private var logHandle: FileHandle?
    public private(set) var currentLogURL: URL?
    private var previous: (time: Date, watts: Double, onBattery: Bool)?
    public private(set) var cumulativeWh: Double = 0.0
    public let sampleInterval: TimeInterval

    public init(sampleInterval: TimeInterval = 10.0) {
        self.sampleInterval = sampleInterval
    }

    public static func appSupportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = base.appendingPathComponent("BatteryLogger", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 清理超過 90 天的舊 CSV 日誌檔
    public static func pruneOldLogs(in directory: URL? = nil) {
        guard let dir = try? (directory ?? appSupportDirectory()),
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.contentModificationDateKey],
                  options: [.skipsHiddenFiles]
              ) else { return }

        let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86400.0)
        for url in urls where url.pathExtension.lowercased() == "csv" {
            if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
               let modDate = values.contentModificationDate,
               modDate < cutoff {
                try? FileManager.default.removeItem(at: url)
                AppLogger.storage.info("Pruned expired CSV log: \(url.lastPathComponent, privacy: .public)")
            }
        }
    }

    public func startNewSession(in directory: URL? = nil) throws -> URL {
        stop()
        let folder = try directory ?? Self.appSupportDirectory()
        Self.pruneOldLogs(in: folder)

        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let file = folder.appendingPathComponent("battery-log-\(stamp).csv")
        try Data(Self.csvHeader.utf8).write(to: file)
        self.logHandle = try FileHandle(forWritingTo: file)
        try self.logHandle?.seekToEnd()
        self.currentLogURL = file
        self.previous = nil
        self.cumulativeWh = 0.0
        AppLogger.storage.info("Started CSV logging session at \(file.path, privacy: .public)")
        return file
    }

    public func appendSample(snapshot value: BatterySnapshot, event: String) {
        guard let handle = logHandle else { return }

        // 若單一 CSV 超過 10 MB，自動輪替新檔
        if let url = currentLogURL,
           let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let fileSize = attrs[.size] as? UInt64,
           fileSize >= Self.maxFileSizeBytes {
            _ = try? startNewSession(in: url.deletingLastPathComponent())
        }

        let now = Date()
        let onBattery = value.externalPower == false
        let watts = value.dischargeWatts ?? 0
        if let previous, onBattery, previous.onBattery {
            let elapsed = now.timeIntervalSince(previous.time)
            if elapsed <= sampleInterval * 2.2 {
                cumulativeWh += (watts + previous.watts) / 2.0 * elapsed / 3600.0
            }
        }
        previous = (now, watts, onBattery)

        let cells: [String] = [
            ISO8601DateFormatter().string(from: now), value.model, value.macOS, value.build,
            value.percent.map { String($0) } ?? "", value.capacity.map { String($0) } ?? "",
            value.fullCapacity.map { String($0) } ?? "", value.voltage.map { String($0) } ?? "",
            value.current.map { String($0) } ?? "", String(format: "%.4f", watts),
            String(format: "%.5f", cumulativeWh), value.cycles.map { String($0) } ?? "",
            value.temperature.map { String(format: "%.1f", $0) } ?? "", value.condition,
            value.externalPower.map { String($0) } ?? "", value.charging.map { String($0) } ?? "", event,
            value.batteryPowerWatts.map { String(format: "%.4f", $0) } ?? "",
            value.cpuTemperature.map { String(format: "%.1f", $0) } ?? ""
        ]
        let row = cells.map { Self.csvEscape($0) }.joined(separator: ",") + "\n"
        handle.write(Data(row.utf8))
        if event == "sleep" || event == "wake" || event == "stop" {
            try? handle.synchronize()
        }
    }

    public func stop() {
        try? logHandle?.synchronize()
        try? logHandle?.close()
        logHandle = nil
    }

    public static func csvEscape(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    public static func parseCSVLine(_ line: String) -> [String] {
        var fields: [String] = []
        var field = ""
        var quoted = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if quoted && i + 1 < chars.count && chars[i + 1] == "\"" {
                    field.append("\"")
                    i += 1
                } else {
                    quoted.toggle()
                }
            } else if c == "," && !quoted {
                fields.append(field)
                field = ""
            } else {
                field.append(c)
            }
            i += 1
        }
        fields.append(field)
        return fields
    }
}
