import SwiftUI
import Foundation

// MARK: - 電化學衰退壓力評級

enum AgingStressLevel: String, CaseIterable, Identifiable {
    case optimal = "極致養生（低壓低溫）"
    case moderate = "溫和健康（正常負載）"
    case elevated = "加速老化（偏高溫或滿充）"
    case critical = "極度疲勞（高溫滿電高負載）"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .optimal: return .green
        case .moderate: return .blue
        case .elevated: return .orange
        case .critical: return .red
        }
    }

    var advice: String {
        switch self {
        case .optimal:
            return "電芯環境極佳，在低溫與最佳電壓區間工作，化學晶格結構穩定。"
        case .moderate:
            return "日常使用壓力正常，建議適度維持 80% 充電上限以延緩老化。"
        case .elevated:
            return "電芯經歷較多高溫或滿電插電時段，正極活性材料析出率偏高，建議移至通風處。"
        case .critical:
            return "偵測到在高溫下長時間進行 100% 重度運算，電芯內部 SEI 膜加劇增厚，請立即降溫或開啟旁路保護。"
        }
    }
}

// MARK: - 電化學模型與卡爾曼濾波服務

@MainActor
final class ElectrochemicalModelService: ObservableObject {
    static let shared = ElectrochemicalModelService()

    // 擴展卡爾曼濾波平滑後的 SOH (濾掉溫度與短期電壓波動雜訊)
    @Published var filteredSOHPercent: Double = 100.0
    @Published var rawSOHPercent: Double = 100.0
    @Published var estimationErrorCovariance: Double = 1.0

    // 電芯老化壓力指數 (0~100 分)
    @Published var agingStressScore: Int = 22
    @Published var stressLevel: AgingStressLevel = .optimal
    @Published var highTempExposureHours: Double = 0.0 // >35°C 累計時長
    @Published var highVoltageDwellHours: Double = 0.0 // >85% 插電飽充停留時長

    // 卡爾曼常數
    private let processNoiseQ: Double = 0.0001 // 電池真實容量衰退是極為緩慢的過程
    private let measurementNoiseR: Double = 0.45 // 測量值受溫度與瞬時電壓影響的雜訊

    private init() {}

    /// 輸入當前健康度百分比、溫度 (°C)、電量百分比、是否外接供電
    func update(rawSOH: Double?, temperatureC: Double?, batteryPercent: Int?, isPlugged: Bool) {
        guard let raw = rawSOH, raw > 0 else { return }
        rawSOHPercent = raw

        // 1. 卡爾曼濾波更新 (Kalman Filter Step)
        // 預測步驟 (Predict)
        let priorEstimate = filteredSOHPercent
        let priorErrorCovariance = estimationErrorCovariance + processNoiseQ

        // 溫度噪聲補償：溫度偏離 25°C 越多，測量噪聲 R 越大
        let tempDiff = abs((temperatureC ?? 25.0) - 25.0)
        let dynamicR = measurementNoiseR * (1.0 + (tempDiff / 10.0))

        // 更新步驟 (Update)
        let kalmanGain = priorErrorCovariance / (priorErrorCovariance + dynamicR)
        filteredSOHPercent = priorEstimate + kalmanGain * (raw - priorEstimate)
        estimationErrorCovariance = (1.0 - kalmanGain) * priorErrorCovariance

        // 2. 阿瑞尼斯 (Arrhenius) 電池老化壓力計算
        let temp = temperatureC ?? 25.0
        let pct = batteryPercent ?? 50

        // 溫度應力係數: e^((T - 25) / 10)
        let thermalStress = max(1.0, exp((temp - 25.0) / 12.0))
        // 電壓應力係數: 電量 > 80% 且插電時，應力呈指數升高
        let voltageStress: Double
        if isPlugged && pct >= 80 {
            voltageStress = 1.0 + pow(Double(pct - 75) / 25.0, 2.0) * 2.5
        } else {
            voltageStress = 1.0
        }

        // 綜合壓力分值 (0~100)
        let rawStress = (thermalStress * 12.0) + (voltageStress * 15.0)
        let clampedScore = Int(max(5, min(98, rawStress)))
        agingStressScore = clampedScore

        if clampedScore <= 30 {
            stressLevel = .optimal
        } else if clampedScore <= 55 {
            stressLevel = .moderate
        } else if clampedScore <= 75 {
            stressLevel = .elevated
        } else {
            stressLevel = .critical
        }
    }
}
