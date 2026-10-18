import Foundation

/// 阿瑞尼斯（Arrhenius）電化學熱力與高壓老化壓力模型（純邏輯、零 UI 依賴）
public struct ArrheniusAgingModel: Sendable {
    public enum StressCategory: String, Sendable, CaseIterable {
        case optimal
        case moderate
        case elevated
        case critical
    }

    public struct Evaluation: Sendable {
        public let score: Int
        public let category: StressCategory
        public let thermalFactor: Double
        public let voltageFactor: Double
    }

    public static func evaluate(temperatureC: Double, batteryPercent: Int, isPlugged: Bool) -> Evaluation {
        let thermalStress = max(1.0, exp((temperatureC - 25.0) / 12.0))
        let voltageStress: Double
        if isPlugged && batteryPercent >= 80 {
            voltageStress = 1.0 + pow(Double(batteryPercent - 75) / 25.0, 2.0) * 2.5
        } else {
            voltageStress = 1.0
        }

        let rawStress = (thermalStress * 12.0) + (voltageStress * 15.0)
        let clampedScore = Int(max(5, min(98, rawStress)))

        let category: StressCategory
        if clampedScore <= 30 {
            category = .optimal
        } else if clampedScore <= 55 {
            category = .moderate
        } else if clampedScore <= 75 {
            category = .elevated
        } else {
            category = .critical
        }

        return Evaluation(
            score: clampedScore,
            category: category,
            thermalFactor: thermalStress,
            voltageFactor: voltageStress
        )
    }
}
