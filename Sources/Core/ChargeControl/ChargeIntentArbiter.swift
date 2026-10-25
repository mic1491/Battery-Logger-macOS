import Foundation

/// 各智慧模式的目前狀態（只描述「想要什麼」，不直接寫入硬體）
public struct ChargeModeState: Equatable, Sendable {
    public var userLimit: Int
    public var thermalPauseActive: Bool
    public var dischargeActive: Bool
    public var boostActive: Bool
    public var sailingPaused: Bool
    public var sailingLowerBound: Int
    public var dockModeEngaged: Bool

    public init(
        userLimit: Int,
        thermalPauseActive: Bool = false,
        dischargeActive: Bool = false,
        boostActive: Bool = false,
        sailingPaused: Bool = false,
        sailingLowerBound: Int = 60,
        dockModeEngaged: Bool = false
    ) {
        self.userLimit = userLimit
        self.thermalPauseActive = thermalPauseActive
        self.dischargeActive = dischargeActive
        self.boostActive = boostActive
        self.sailingPaused = sailingPaused
        self.sailingLowerBound = sailingLowerBound
        self.dockModeEngaged = dockModeEngaged
    }
}

public enum ChargeIntentReason: String, Equatable, Sendable {
    case thermal, discharge, boost, sailing, dock, user
}

/// 仲裁後唯一要套用到硬體的充電意圖
public struct ChargeIntent: Equatable, Sendable {
    public var effectiveLimit: Int
    public var pauseCharging: Bool
    public var reason: ChargeIntentReason

    public init(effectiveLimit: Int, pauseCharging: Bool, reason: ChargeIntentReason) {
        self.effectiveLimit = effectiveLimit
        self.pauseCharging = pauseCharging
        self.reason = reason
    }
}

/// 充電上限仲裁器：所有模式只回報狀態，由此處依優先順序決定唯一的上限與暫停狀態
/// 優先順序：高溫保護 > 主動放電 > 外出衝刺 > 航行滑行 > 桌面底座 > 使用者上限
public enum ChargeIntentArbiter {
    public static let minimumLimit = 50
    public static let thermalCapLimit = 80
    public static let dockLimit = 75

    public static func resolve(_ state: ChargeModeState) -> ChargeIntent {
        let user = clamp(state.userLimit)

        if state.thermalPauseActive {
            return ChargeIntent(effectiveLimit: min(user, thermalCapLimit), pauseCharging: true, reason: .thermal)
        }
        if state.dischargeActive {
            return ChargeIntent(effectiveLimit: user, pauseCharging: false, reason: .discharge)
        }
        if state.boostActive {
            return ChargeIntent(effectiveLimit: 100, pauseCharging: false, reason: .boost)
        }
        if state.sailingPaused {
            return ChargeIntent(effectiveLimit: clamp(min(user, state.sailingLowerBound)), pauseCharging: false, reason: .sailing)
        }
        if state.dockModeEngaged && user > dockLimit {
            return ChargeIntent(effectiveLimit: dockLimit, pauseCharging: false, reason: .dock)
        }
        return ChargeIntent(effectiveLimit: user, pauseCharging: false, reason: .user)
    }

    public static func clamp(_ limit: Int) -> Int {
        max(minimumLimit, min(100, limit))
    }
}
