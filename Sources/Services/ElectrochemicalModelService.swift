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

// MARK: - 電化學模型與卡爾曼濾波服務（委派 Core/Analytics 引擎）

@MainActor
final class ElectrochemicalModelService: ObservableObject {
    static let shared = ElectrochemicalModelService()

    @Published var filteredSOHPercent: Double = 100.0
    @Published var rawSOHPercent: Double = 100.0
    @Published var estimationErrorCovariance: Double = 1.0

    @Published var agingStressScore: Int = 22
    @Published var stressLevel: AgingStressLevel = .optimal
    @Published var highTempExposureHours: Double = 0.0
    @Published var highVoltageDwellHours: Double = 0.0

    private var kalman = KalmanSOHFilter()

    private init() {}

    func update(rawSOH: Double?, temperatureC: Double?, batteryPercent: Int?, isPlugged: Bool) {
        guard let raw = rawSOH, raw > 0 else { return }
        let temp = temperatureC ?? 25.0
        let pct = batteryPercent ?? 50

        filteredSOHPercent = kalman.update(rawSOH: raw, temperatureC: temp)
        rawSOHPercent = kalman.rawSOHPercent
        estimationErrorCovariance = kalman.estimationErrorCovariance

        let eval = ArrheniusAgingModel.evaluate(temperatureC: temp, batteryPercent: pct, isPlugged: isPlugged)
        agingStressScore = eval.score
        switch eval.category {
        case .optimal: stressLevel = .optimal
        case .moderate: stressLevel = .moderate
        case .elevated: stressLevel = .elevated
        case .critical: stressLevel = .critical
        }
    }
}
