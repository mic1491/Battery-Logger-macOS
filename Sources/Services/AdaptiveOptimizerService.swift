import SwiftUI
import Foundation

// MARK: - 使用者作息輪廓

enum UserWorkStyle: String, CaseIterable, Identifiable, Codable {
    case deskBound = "桌面常駐型（插電偏多）"
    case mobileNomad = "行動遊牧型（頻繁外出）"
    case balancedHybrid = "混合彈性型"
    case unknown = "作息學習中（資料不足）"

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

/// 建議策略（僅建議，不會自動改寫硬體充電上限）
enum AdaptivePowerStrategy: String, CaseIterable, Identifiable {
    case bypassHealth = "🛡️ 建議：維持充電上限保護"
    case preChargeDeparture = "⚡️ 建議：即將外出，可考慮充至 100%"
    case ecoThrottling = "🍃 電池供電中：留意背景耗電"
    case learning = "📚 作息學習中"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .bypassHealth:
            return "依你過去的紀錄，這個時段通常插著電，維持上限可減少高電壓老化。"
        case .preChargeDeparture:
            return "依你過去的紀錄，下一小時通常會拔電。需要時可手動開啟衝刺模式。"
        case .ecoThrottling:
            return "目前使用電池供電，可參考下方異常耗電偵測。"
        case .learning:
            return "累積約 3 天紀錄後才會提供建議，目前不做任何判斷。"
        }
    }
}

// MARK: - 作息學習服務（資料持久化、每 10 分鐘取樣一次）

@MainActor
final class AdaptiveOptimizerService: ObservableObject {
    static let shared = AdaptiveOptimizerService()

    @Published var isAutoAdaptiveEnabled: Bool {
        didSet { UserDefaults.standard.set(isAutoAdaptiveEnabled, forKey: "adaptiveSuggestionsEnabled") }
    }
    @Published var detectedWorkStyle: UserWorkStyle = .unknown
    @Published var currentStrategy: AdaptivePowerStrategy = .learning
    @Published var deskHoursWeeklyPercent: Double = 0
    @Published var mobileHoursWeeklyPercent: Double = 0
    @Published var confidenceScore: Double = 0

    /// 每小時插電機率（0.5 = 中性，未知）
    @Published private(set) var hourlyPluggedProbability: [Double]
    private var sampleCount: Int
    private var lastSampleAt: Date = .distantPast

    private let sampleInterval: TimeInterval = 600           // 10 分鐘
    private let minSamplesForAdvice = 3 * 24 * 6               // 約 3 天
    private let fullConfidenceSamples = 14 * 24 * 6            // 約 2 週

    private init() {
        let d = UserDefaults.standard
        self.isAutoAdaptiveEnabled = d.object(forKey: "adaptiveSuggestionsEnabled") as? Bool ?? true
        let saved = d.array(forKey: "adaptiveHourlyProb") as? [Double]
        self.hourlyPluggedProbability = (saved?.count == 24) ? saved! : Array(repeating: 0.5, count: 24)
        self.sampleCount = d.integer(forKey: "adaptiveSampleCount")
        evaluateProfile()
    }

    func recordSample(isPlugged: Bool) {
        let now = Date()
        guard now.timeIntervalSince(lastSampleAt) >= sampleInterval else { return }
        lastSampleAt = now

        let hour = Calendar.current.component(.hour, from: now)
        let cur = hourlyPluggedProbability[hour]
        hourlyPluggedProbability[hour] = cur * 0.9 + (isPlugged ? 0.1 : 0.0)
        sampleCount += 1

        let d = UserDefaults.standard
        d.set(hourlyPluggedProbability, forKey: "adaptiveHourlyProb")
        d.set(sampleCount, forKey: "adaptiveSampleCount")
        evaluateProfile(isPluggedNow: isPlugged)
    }

    func evaluateProfile(isPluggedNow: Bool? = nil) {
        confidenceScore = min(1.0, Double(sampleCount) / Double(fullConfidenceSamples))

        guard sampleCount >= minSamplesForAdvice else {
            detectedWorkStyle = .unknown
            currentStrategy = .learning
            deskHoursWeeklyPercent = 0
            mobileHoursWeeklyPercent = 0
            return
        }

        let avg = hourlyPluggedProbability.reduce(0, +) / 24.0
        deskHoursWeeklyPercent = avg * 100
        mobileHoursWeeklyPercent = (1 - avg) * 100
        detectedWorkStyle = avg >= 0.7 ? .deskBound : (avg <= 0.5 ? .mobileNomad : .balancedHybrid)

        let hour = Calendar.current.component(.hour, from: Date())
        let p = hourlyPluggedProbability[hour]
        let next = hourlyPluggedProbability[(hour + 1) % 24]

        if isPluggedNow == false {
            currentStrategy = .ecoThrottling
        } else if p > 0.6 && next < 0.45 {
            currentStrategy = .preChargeDeparture
        } else {
            currentStrategy = .bypassHealth
        }
    }
}
