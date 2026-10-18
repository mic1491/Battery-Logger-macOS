import Foundation

/// `pmset -g log` 真實睡眠與 DarkWake 日誌解析器（純核心邏輯，支援附錄 B 格式與單元測試）
public enum PMSetLogParser {
    public struct SleepSessionAnalysis: Sendable {
        public let sleepStart: Date?
        public let wakeEnd: Date?
        public let startChargePercent: Int?
        public let endChargePercent: Int?
        public let drainPercent: Int
        public let totalDarkWakes: Int
        public let reasonCounts: [String: Int]
        public let wakeRequestProcesses: [String: Int]
        public let chargeCurve: [(date: Date, percent: Int)]
        public let tcpKeepAliveActive: Bool

        public var topReason: String? {
            reasonCounts.max(by: { $0.value < $1.value })?.key
        }

        public var topProcess: String? {
            wakeRequestProcesses.max(by: { $0.value < $1.value })?.key
        }
    }

    /// 解析 `pmset -g log` 區段文字
    public static func parse(logText: String, since startFilter: Date? = nil) -> SleepSessionAnalysis {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"

        var sleepStart: Date?
        var wakeEnd: Date?
        var startPct: Int?
        var endPct: Int?
        var totalDarkWakes = 0
        var reasonCounts: [String: Int] = [:]
        var wakeRequestProcesses: [String: Int] = [:]
        var chargeCurve: [(date: Date, percent: Int)] = []
        var tcpKeepAliveActive = false

        let chargeRegex = try? NSRegularExpression(pattern: #"\(Charge:\s*(\d+)%\)"#, options: .caseInsensitive)
        let darkWakeReasonRegex = try? NSRegularExpression(pattern: #"due to\s+([^\s:/]+)"#, options: .caseInsensitive)
        let wakeRequestProcRegex = try? NSRegularExpression(pattern: #"\*?process=([A-Za-z0-9_.\-]+)"#)

        let lines = logText.split(whereSeparator: \.isNewline).map(String.init)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 25 else { continue }
            let tsString = String(trimmed.prefix(25))
            let eventDate = dateFormatter.date(from: tsString)

            if let startFilter, let eventDate, eventDate < startFilter {
                continue
            }

            let nsLine = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            var lineCharge: Int?
            if let match = chargeRegex?.firstMatch(in: trimmed, range: nsLine),
               let r = Range(match.range(at: 1), in: trimmed) {
                lineCharge = Int(trimmed[r])
            }

            if trimmed.contains("TCPKeepAlive=active") {
                tcpKeepAliveActive = true
            }

            if trimmed.contains("Entering Sleep state") {
                if sleepStart == nil {
                    sleepStart = eventDate
                    if let lineCharge { startPct = lineCharge }
                }
                if let eventDate, let lineCharge {
                    chargeCurve.append((eventDate, lineCharge))
                }
            } else if trimmed.contains("DarkWake") {
                totalDarkWakes += 1
                if let match = darkWakeReasonRegex?.firstMatch(in: trimmed, range: nsLine),
                   let r = Range(match.range(at: 1), in: trimmed) {
                    let reason = String(trimmed[r])
                    reasonCounts[reason, default: 0] += 1
                } else {
                    reasonCounts["Unknown", default: 0] += 1
                }
                if let eventDate, let lineCharge {
                    chargeCurve.append((eventDate, lineCharge))
                }
            } else if trimmed.contains("Wake Requests") {
                if let matches = wakeRequestProcRegex?.matches(in: trimmed, range: nsLine) {
                    for m in matches {
                        if let r = Range(m.range(at: 1), in: trimmed) {
                            let proc = String(trimmed[r])
                            wakeRequestProcesses[proc, default: 0] += 1
                        }
                    }
                }
            } else if trimmed.range(of: #"^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\s+[+\-]\d{4}\s+Wake\s+"#, options: .regularExpression) != nil {
                wakeEnd = eventDate
                if let lineCharge {
                    endPct = lineCharge
                    if let eventDate {
                        chargeCurve.append((eventDate, lineCharge))
                    }
                }
            }
        }

        if startPct == nil { startPct = chargeCurve.first?.percent }
        if endPct == nil { endPct = chargeCurve.last?.percent }
        let drain = max(0, (startPct ?? 0) - (endPct ?? 0))

        return SleepSessionAnalysis(
            sleepStart: sleepStart,
            wakeEnd: wakeEnd,
            startChargePercent: startPct,
            endChargePercent: endPct,
            drainPercent: drain,
            totalDarkWakes: totalDarkWakes,
            reasonCounts: reasonCounts,
            wakeRequestProcesses: wakeRequestProcesses,
            chargeCurve: chargeCurve,
            tcpKeepAliveActive: tcpKeepAliveActive
        )
    }

    /// 讀取系統 `pmset -g log` 最後片段並解析最近一次睡眠週期
    public static func parseRecentSystemLog(tailLines: Int = 600) -> SleepSessionAnalysis? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["-g", "log"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do { try proc.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard let fullText = String(data: data, encoding: .utf8), !fullText.isEmpty else { return nil }
        let lines = fullText.split(whereSeparator: \.isNewline)
        let tail = lines.suffix(tailLines).joined(separator: "\n")
        return parse(logText: tail)
    }
}
