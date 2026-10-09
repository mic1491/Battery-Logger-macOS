import SwiftUI
import Foundation

// MARK: - 使用者作息習慣輪廓模型 (User Habit Profile)

enum UserWorkStyle: String, CaseIterable, Identifiable, Codable {
    case deskBound = "桌面常駐型（插電偏多）"
    case mobileNomad = "行動遊牧型（頻繁外出）"
    case balancedHybrid = "混合彈性型（規律通勤）"
    case unknown = "作息學習中（需累積 24 小時）"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .deskBound: return "desktopcomputer"
        case .mobileNomad: return "laptopcomputer.and.arrow.right"
        case .balancedHybrid: return "arrow.left.arrow.right"
        case .unknown: return "sparkles"
        }
    }

    var color: Color {
        switch self {
        case .deskBound: return .blue
        case .mobileNomad: return .orange
        case .balancedHybrid: return .green
        case .unknown: return .purple
        }
    }
}

enum AdaptivePowerStrategy: String, CaseIterable, Identifiable {
    case bypassHealth = "🛡️ 智慧旁路模式（80% 養生保護）"
    case preChargeDeparture = "⚡️ 智慧出門預充（自動升至 100%）"
    case ecoThrottling = "🍃 行動長續航守護（主動省電降載）"
    case balancedStandard = "⚖️ 平衡智慧調度（標準供電）"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .bypassHealth:
            return "系統判定您處於常駐辦公時段，將上限錨定在 80%，避免鋰電芯飽充高壓加速老化。"
        case .preChargeDeparture:
            return "根據歷史作息，預測您即將拔除電源出門，已提前切換平緩預充至 100%。"
        case .ecoThrottling:
            return "目前處於電池供電且剩餘電量偏低，自動建議抑制背景無效偷電進程與降低功耗。"
        case .balancedStandard:
            return "即時監控系統負載與供電效率，維持標準平衡運作。"
        }
    }
}

// MARK: - 自適應優化引擎 (Adaptive Optimizer Engine)

@MainActor
final class AdaptiveOptimizerService: ObservableObject {
    static let shared = AdaptiveOptimizerService()

    @Published var isAutoAdaptiveEnabled: Bool {
        didSet { UserDefaults.standard.set(isAutoAdaptiveEnabled, forKey: "isAutoAdaptiveEnabled") }
    }
    @Published var detectedWorkStyle: UserWorkStyle = .balancedHybrid
    @Published var currentStrategy: AdaptivePowerStrategy = .bypassHealth
    @Published var deskHoursWeeklyPercent: Double = 72.0 // 插電時段百分比
    @Published var mobileHoursWeeklyPercent: Double = 28.0 // 電池外出時段百分比
    @Published var nextPredictedDeparture: Date?
    @Published var confidenceScore: Double = 0.88 // 信心度 88%
    @Published var lastOptimizationAction: String = "已依據平日作息啟動 80% 旁路保護"

    // 24小時插電熱度矩陣 (0~23 小時，0.0~1.0 機率插電)
    @Published var hourlyPluggedProbability: [Double] = [
        0.95, 0.95, 0.95, 0.95, 0.95, 0.95, // 0-5 凌晨睡眠插電
        0.80, 0.40, 0.20, 0.85, 0.90, 0.90, // 6-11 早晨通勤外出、上午辦公插電
        0.75, 0.85, 0.90, 0.85, 0.80, 0.40, // 12-17 午休、下午辦公、傍晚通勤
        0.30, 0.70, 0.85, 0.90, 0.95, 0.95  // 18-23 晚餐外出、夜間家用插電
    ]

    private init() {
        self.isAutoAdaptiveEnabled = UserDefaults.standard.object(forKey: "isAutoAdaptiveEnabled") as? Bool ?? true
        evaluateProfile()
    }

    func recordSample(isPlugged: Bool, batteryPercent: Int) {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: Date())
        if hour >= 0 && hour < hourlyPluggedProbability.count {
            let current = hourlyPluggedProbability[hour]
            // EWMA 更新
            let updated = (current * 0.9) + ((isPlugged ? 1.0 : 0.0) * 0.1)
            hourlyPluggedProbability[hour] = max(0.0, min(1.0, updated))
        }
        evaluateProfile()
    }

    func evaluateProfile() {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: Date())
        let plugProb = (hour < hourlyPluggedProbability.count) ? hourlyPluggedProbability[hour] : 0.5
        let nextHour = (hour + 1) % 24
        let nextPlugProb = (nextHour < hourlyPluggedProbability.count) ? hourlyPluggedProbability[nextHour] : 0.5

        let avgProb = hourlyPluggedProbability.reduce(0.0, +) / Double(hourlyPluggedProbability.count)
        deskHoursWeeklyPercent = avgProb * 100.0
        mobileHoursWeeklyPercent = (1.0 - avgProb) * 100.0

        if deskHoursWeeklyPercent >= 70.0 {
            detectedWorkStyle = .deskBound
        } else if mobileHoursWeeklyPercent >= 50.0 {
            detectedWorkStyle = .mobileNomad
        } else {
            detectedWorkStyle = .balancedHybrid
        }

        // 預測策略：如果當前插電，但下一時段拔電出門機率顯著增加（例如從 0.8 驟降至 0.3）
        if plugProb > 0.6 && nextPlugProb < 0.45 {
            currentStrategy = .preChargeDeparture
            nextPredictedDeparture = calendar.date(byAdding: .hour, value: 1, to: Date())
            lastOptimizationAction = "偵測到即將迎來外出時段，建議自動預充至 100%"
        } else if plugProb > 0.5 {
            currentStrategy = .bypassHealth
            nextPredictedDeparture = nil
            lastOptimizationAction = "桌面常駐辦公中，維持 80% 旁路供電保護"
        } else {
            currentStrategy = .ecoThrottling
            lastOptimizationAction = "處於電池移動情境，啟動背景能耗守護"
        }
    }
}
