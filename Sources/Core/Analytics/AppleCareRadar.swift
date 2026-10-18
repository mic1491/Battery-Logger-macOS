import Foundation

/// AppleCare+ 80% 保固換新門檻（79.5%）日期推算核心引擎（純邏輯、無 UI 依賴）
public enum AppleCareRadar {
    public enum ConfidenceBand: String, Sendable {
        case high
        case moderate
        case unlikely
    }

    public struct Projection: Sendable {
        public let currentSOH: Double
        public let targetSOH: Double
        public let cycles: Int
        public let estimatedMonthlyDrop: Double
        public let daysUntilTarget: Int
        public let estimatedTargetDate: Date
        public let appleCareExpiryDate: Date
        public let willReachBeforeExpiry: Bool
        public let daysBuffer: Int
        public let confidence: ConfidenceBand
    }

    public static func evaluate(
        currentSOH: Double,
        cycles: Int,
        expiryDate: Date,
        referenceDate: Date = Date(),
        targetSOH: Double = 79.5
    ) -> Projection {
        if currentSOH <= 80.0 {
            let buffer = max(0, Int(expiryDate.timeIntervalSince(referenceDate) / 86400))
            return Projection(
                currentSOH: currentSOH,
                targetSOH: targetSOH,
                cycles: cycles,
                estimatedMonthlyDrop: 0.4,
                daysUntilTarget: 0,
                estimatedTargetDate: referenceDate,
                appleCareExpiryDate: expiryDate,
                willReachBeforeExpiry: referenceDate <= expiryDate,
                daysBuffer: buffer,
                confidence: .high
            )
        }

        let neededDrop = currentSOH - targetSOH
        let monthlyRate = max(0.15, min(0.85, Double(cycles) / 300.0 * 0.35))
        let monthsNeeded = neededDrop / monthlyRate
        let daysNeeded = max(1, Int(monthsNeeded * 30.4))

        let targetDate = Calendar.current.date(byAdding: .day, value: daysNeeded, to: referenceDate) ?? referenceDate
        let daysUntilExpiry = Int(expiryDate.timeIntervalSince(referenceDate) / 86400)
        let willReach = targetDate <= expiryDate
        let bufferDays = daysUntilExpiry - daysNeeded

        let confidence: ConfidenceBand
        if willReach {
            confidence = bufferDays > 60 ? .high : .moderate
        } else {
            confidence = .unlikely
        }

        return Projection(
            currentSOH: currentSOH,
            targetSOH: targetSOH,
            cycles: cycles,
            estimatedMonthlyDrop: monthlyRate,
            daysUntilTarget: daysNeeded,
            estimatedTargetDate: targetDate,
            appleCareExpiryDate: expiryDate,
            willReachBeforeExpiry: willReach,
            daysBuffer: bufferDays,
            confidence: confidence
        )
    }
}
