import Foundation

/// 指數加權移動平均（EWMA）放電基準線與突波偵測器（純邏輯、可單元測試）
public struct EWMAAnomalyDetector: Sendable {
    public private(set) var dynamicBaselineWatts: Double
    public private(set) var isAnomalySurgeActive: Bool = false
    public private(set) var surgeWattsDelta: Double = 0.0
    public private(set) var surgeCount: Int = 0

    public let alpha: Double
    public let anomalyThresholdRatio: Double
    public let minimumSurgeDeltaWatts: Double

    public init(
        initialBaselineWatts: Double = 6.8,
        alpha: Double = 0.15,
        anomalyThresholdRatio: Double = 1.75,
        minimumSurgeDeltaWatts: Double = 4.5
    ) {
        self.dynamicBaselineWatts = initialBaselineWatts
        self.alpha = alpha
        self.anomalyThresholdRatio = anomalyThresholdRatio
        self.minimumSurgeDeltaWatts = minimumSurgeDeltaWatts
    }

    public struct EvaluationResult: Sendable {
        public let isSurge: Bool
        public let baselineWatts: Double
        public let deltaWatts: Double
        public let ratio: Double
        public let surgeCount: Int
    }

    @discardableResult
    public mutating func evaluate(dischargeWatts: Double?) -> EvaluationResult {
        guard let currentW = dischargeWatts, currentW > 0.5 else {
            isAnomalySurgeActive = false
            surgeWattsDelta = 0.0
            return EvaluationResult(
                isSurge: false,
                baselineWatts: dynamicBaselineWatts,
                deltaWatts: 0.0,
                ratio: 0.0,
                surgeCount: surgeCount
            )
        }

        let delta = currentW - dynamicBaselineWatts
        let ratio = currentW / max(dynamicBaselineWatts, 1.0)

        if delta >= minimumSurgeDeltaWatts && ratio >= anomalyThresholdRatio {
            if !isAnomalySurgeActive {
                surgeCount += 1
            }
            isAnomalySurgeActive = true
            surgeWattsDelta = delta
        } else {
            isAnomalySurgeActive = false
            surgeWattsDelta = 0.0
            dynamicBaselineWatts = (alpha * currentW) + ((1.0 - alpha) * dynamicBaselineWatts)
        }

        return EvaluationResult(
            isSurge: isAnomalySurgeActive,
            baselineWatts: dynamicBaselineWatts,
            deltaWatts: surgeWattsDelta,
            ratio: ratio,
            surgeCount: surgeCount
        )
    }
}
