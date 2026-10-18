import SwiftUI
import Foundation

public struct AppleCareRadarForecast: Sendable {
    public let currentSOH: Double
    public let targetSOH: Double = 79.5
    public let cycles: Int
    public let estimatedMonthlyDrop: Double
    public let daysUntilTarget: Int
    public let estimatedTargetDate: Date
    public let appleCareExpiryDate: Date
    public let willReachBeforeExpiry: Bool
    public let daysBuffer: Int
    public let claimConfidence: ConfidenceLevel
    public let recommendation: String
    public let estimatedClaimValue: String = "NT$ 7,500 (免費換新電池與鍵盤總成)"

    public enum ConfidenceLevel: String, Sendable {
        case high = "高機率出保換新"
        case moderate = "邊緣區間"
        case unlikely = "電芯健康（出保機率低）"

        public var color: Color {
            switch self {
            case .high: return .green
            case .moderate: return .orange
            case .unlikely: return .blue
            }
        }

        public var icon: String {
            switch self {
            case .high: return "checkmark.seal.fill"
            case .moderate: return "exclamationmark.triangle.fill"
            case .unlikely: return "shield.fill"
            }
        }
    }
}

@MainActor
public final class AppleCareRadarService: ObservableObject {
    public static let shared = AppleCareRadarService()

    @Published public var expiryDate: Date {
        didSet {
            UserDefaults.standard.set(expiryDate.timeIntervalSince1970, forKey: "applecare_expiry_ts")
        }
    }

    @Published public var forecast: AppleCareRadarForecast?

    public init() {
        let savedTs = UserDefaults.standard.double(forKey: "applecare_expiry_ts")
        if savedTs > 0 {
            self.expiryDate = Date(timeIntervalSince1970: savedTs)
        } else {
            self.expiryDate = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
        }
    }

    public func calculateForecast(currentSOH: Double?, cycles: Int?) {
        guard let soh = currentSOH, soh > 0 else {
            self.forecast = nil
            return
        }

        let proj = AppleCareRadar.evaluate(currentSOH: soh, cycles: cycles ?? 100, expiryDate: expiryDate)
        let confidence: AppleCareRadarForecast.ConfidenceLevel
        let rec: String

        if proj.currentSOH <= 80.0 {
            confidence = .high
            rec = "🎉 您的電池健康度已低於 80%！只要在保固期內，請直接至 Apple Store 直營店 Genius Bar 預約免費換新總成！"
        } else if proj.willReachBeforeExpiry {
            if proj.daysBuffer > 60 {
                confidence = .high
                rec = "🎯 出保換新機率極高！預估在保固到期前約 \(proj.daysBuffer) 天自然降至 79%，可把握 AppleCare+ 權益免費更換原廠全新電池總成。"
            } else {
                confidence = .moderate
                rec = "⏳ 處於邊緣時限。建議平時外出多以純電池工作，略微提高正常循環，可在保固截止前順利達成免費出保門檻。"
            }
        } else {
            confidence = .unlikely
            rec = "🛡️ 您的電池體質極為優秀，老化速度非常緩慢，預計保固過期時健康度仍在 80% 以上。建議享受良好的電池壽命，維持當前充電上限保護。"
        }

        self.forecast = AppleCareRadarForecast(
            currentSOH: proj.currentSOH,
            cycles: proj.cycles,
            estimatedMonthlyDrop: proj.estimatedMonthlyDrop,
            daysUntilTarget: proj.daysUntilTarget,
            estimatedTargetDate: proj.estimatedTargetDate,
            appleCareExpiryDate: proj.appleCareExpiryDate,
            willReachBeforeExpiry: proj.willReachBeforeExpiry,
            daysBuffer: proj.daysBuffer,
            claimConfidence: confidence,
            recommendation: rec
        )
    }

    public func setQuickExpiry(yearsFromNow: Int) {
        if let d = Calendar.current.date(byAdding: .year, value: yearsFromNow, to: Date()) {
            self.expiryDate = d
        }
    }
}
