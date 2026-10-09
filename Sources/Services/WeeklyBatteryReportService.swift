import SwiftUI
import Foundation

// MARK: - 每週電池報告資料模型

struct WeeklyBatteryReportData: Identifiable {
    let id = UUID()
    let weekDateRangeString: String
    let daysOfData: Int                 // 實際有紀錄的天數
    let totalCyclesBurned: Double?      // 期間循環增量（資料不足為 nil）
    let averageTemperatureC: Double?
    let maxTemperatureC: Double?
    let averageDischargeWatts: Double
    let plugInDeskRatioPercent: Double
    let anomalySurgesCount: Int
    let overallHealthScore: Int
    let appleCareStatusSummary: String
    let aiPersonalizedAdvice: [String]
}

// MARK: - 週報生成服務（僅使用實際紀錄，不填補假數據）

@MainActor
final class WeeklyBatteryReportService: ObservableObject {
    static let shared = WeeklyBatteryReportService()

    @Published var latestReport: WeeklyBatteryReportData?
    @Published var isGenerating: Bool = false

    private init() {}

    func generateReport(snapshot: BatterySnapshot, history: [BatteryDailyHealthRecord]) {
        isGenerating = true
        defer { isGenerating = false }

        let recent = Array(history.suffix(7))
        let rangeStr: String = {
            guard let f = recent.first?.date, let l = recent.last?.date else { return "尚無每日紀錄" }
            return "\(f) ~ \(l)"
        }()

        // 循環增量：需至少 2 天紀錄
        var cyclesDelta: Double?
        if recent.count >= 2, let f = recent.first, let l = recent.last {
            cyclesDelta = Double(max(0, l.cycles - f.cycles))
        }

        // 溫度：每日紀錄 + 當下讀數
        var temps = recent.compactMap { $0.temperature }
        if let t = snapshot.temperature { temps.append(t) }
        let avgT = temps.isEmpty ? nil : temps.reduce(0, +) / Double(temps.count)
        let maxT = temps.max()

        let health = snapshot.healthPercent ?? recent.last?.health ?? 0

        var advice: [String] = []
        if health >= 90 {
            advice.append("⭐️ 電池健康度 \(String(format: "%.1f%%", health))，容量保持良好。")
        } else if health >= 80 {
            advice.append("🛡️ 健康度 \(String(format: "%.1f%%", health))，建議插電時維持充電上限保護。")
        } else if health > 0 {
            advice.append("⚠️ 健康度已低於 80%，若有 AppleCare+ 可預約檢測。")
        }
        if let m = maxT {
            advice.append(m > 35
                ? "🔥 期間最高溫 \(String(format: "%.1f°C", m))，高負載時建議改善散熱。"
                : "❄️ 期間最高溫 \(String(format: "%.1f°C", m))，溫度控制良好。")
        }
        if recent.count < 7 {
            advice.append("ℹ️ 目前僅有 \(recent.count) 天紀錄，累積滿 7 天後週報會更準確。")
        }

        latestReport = WeeklyBatteryReportData(
            weekDateRangeString: rangeStr,
            daysOfData: recent.count,
            totalCyclesBurned: cyclesDelta,
            averageTemperatureC: avgT,
            maxTemperatureC: maxT,
            averageDischargeWatts: PowerAnomalyDetector.shared.dynamicBaselineWatts,
            plugInDeskRatioPercent: AdaptiveOptimizerService.shared.deskHoursWeeklyPercent,
            anomalySurgesCount: PowerAnomalyDetector.shared.surgeCount,
            overallHealthScore: max(0, min(100, Int(health.rounded()))),
            appleCareStatusSummary: AppleCareRadarService.shared.forecast?.recommendation ?? "AppleCare+ 預測資料不足。",
            aiPersonalizedAdvice: advice
        )
    }
}
