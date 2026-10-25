import Foundation

/// 硬體充電控制器協定（解耦 Intel BCLM 與 Apple Silicon 閉環充電控制）
public protocol ChargeControlling: Sendable {
    var architectureName: String { get }
    func setChargeLimit(_ percent: Int) async -> (success: Bool, error: String?)
    func setForceDischargeOnAC(_ enabled: Bool) async -> (success: Bool, error: String?)
}

/// Intel Mac 硬體 BCLM 暫存器充電控制器
public struct IntelBCLMController: ChargeControlling {
    public let architectureName = "Intel (SMC BCLM)"
    private let setLimitHandler: @Sendable (Int) async -> (Bool, String?)
    private let setDischargeHandler: @Sendable (Bool) async -> (Bool, String?)

    public init(
        setLimitHandler: @escaping @Sendable (Int) async -> (Bool, String?),
        setDischargeHandler: @escaping @Sendable (Bool) async -> (Bool, String?)
    ) {
        self.setLimitHandler = setLimitHandler
        self.setDischargeHandler = setDischargeHandler
    }

    public func setChargeLimit(_ percent: Int) async -> (success: Bool, error: String?) {
        let clamped = max(50, min(100, percent))
        return await setLimitHandler(clamped)
    }

    public func setForceDischargeOnAC(_ enabled: Bool) async -> (success: Bool, error: String?) {
        return await setDischargeHandler(enabled)
    }
}

/// Apple Silicon (M1–M4) 軟體閉環與 CHTE/CH0B 充電控制器
public struct AppleSiliconController: ChargeControlling {
    public let architectureName = "Apple Silicon (SMC CHTE/CH0B)"
    public let hysteresisPercent: Int
    private let setLimitHandler: @Sendable (Int) async -> (Bool, String?)
    private let setInhibitHandler: @Sendable (Bool) async -> (Bool, String?)
    private let setDischargeHandler: @Sendable (Bool) async -> (Bool, String?)

    public init(
        hysteresisPercent: Int = 3,
        setLimitHandler: @escaping @Sendable (Int) async -> (Bool, String?),
        setInhibitHandler: @escaping @Sendable (Bool) async -> (Bool, String?),
        setDischargeHandler: @escaping @Sendable (Bool) async -> (Bool, String?)
    ) {
        self.hysteresisPercent = max(1, min(10, hysteresisPercent))
        self.setLimitHandler = setLimitHandler
        self.setInhibitHandler = setInhibitHandler
        self.setDischargeHandler = setDischargeHandler
    }

    public func setChargeLimit(_ percent: Int) async -> (success: Bool, error: String?) {
        let clamped = max(50, min(100, percent))
        return await setLimitHandler(clamped)
    }

    public func setForceDischargeOnAC(_ enabled: Bool) async -> (success: Bool, error: String?) {
        return await setDischargeHandler(enabled)
    }

    /// 閉環控制評估：電量 ≥ 上限時禁止充電；電量 ≤ 上限 - 遲滯值時恢復充電
    public func evaluateClosedLoop(currentPercent: Int, targetLimit: Int, currentlyInhibited: Bool) -> Bool {
        ChargeSafetyPolicy.closedLoopInhibit(
            currentPercent: currentPercent,
            targetLimit: targetLimit,
            currentlyInhibited: currentlyInhibited,
            hysteresisPercent: hysteresisPercent
        )
    }
}

/// 特權 Helper 每次閉迴路評估的安全決策（純函式，供 Helper 與單元測試共用）
/// - 暫停充電鎖（如高溫保護）以租約形式存在，App 未續約時自動到期，閉迴路不得覆蓋有效租約
/// - 主動放電（停用電源轉接器）在電量降至上限或安全下限時一律自動解除，不依賴 App 存活
public enum ChargeSafetyPolicy {
    /// 暫停充電鎖租約長度：App 異常結束後最多此時間即自動恢復充電
    public static let defaultHoldLease: TimeInterval = 30 * 60
    /// App 續約間隔（需小於租約長度）
    public static let holdRenewInterval: TimeInterval = 10 * 60
    /// 主動放電絕對安全下限
    public static let dischargeFloorPercent = 20

    public struct Decision: Equatable, Sendable {
        public var inhibitCharging: Bool
        public var adapterDisabled: Bool

        public init(inhibitCharging: Bool, adapterDisabled: Bool) {
            self.inhibitCharging = inhibitCharging
            self.adapterDisabled = adapterDisabled
        }
    }

    /// 睡眠期間假設的最快充電速度（%/分鐘，取快充上緣以避免低估）
    public static let sleepAssumedChargeRatePerMinute = 1.5
    public static let sleepMinCheckInterval: TimeInterval = 3 * 60
    public static let sleepMaxCheckInterval: TimeInterval = 60 * 60

    /// 軟體閉迴路在睡眠中不會執行；若入睡時仍在充電且低於上限，回傳應排程喚醒檢查的延遲秒數
    /// 以最快充電速度估算抵達上限所需時間，喚醒後再次評估並重新排程，逐步逼近上限
    public static func sleepWakeCheckDelay(
        currentPercent: Int?,
        chargeLimit: Int,
        onAC: Bool,
        chargingInhibited: Bool,
        closedLoopEnabled: Bool
    ) -> TimeInterval? {
        guard closedLoopEnabled, onAC, !chargingInhibited, chargeLimit < 100,
              let pct = currentPercent, pct < chargeLimit else { return nil }
        let minutes = Double(chargeLimit - pct) / sleepAssumedChargeRatePerMinute
        return min(sleepMaxCheckInterval, max(sleepMinCheckInterval, minutes * 60))
    }

    /// 租約是否有效；到期時間異常遙遠（如系統時鐘回撥或狀態檔損毀）視為無效
    public static func isHoldActive(expiresAt: Date?, now: Date, maxLease: TimeInterval = defaultHoldLease) -> Bool {
        guard let expiresAt else { return false }
        let remaining = expiresAt.timeIntervalSince(now)
        return remaining > 0 && remaining <= maxLease + 60
    }

    /// 閉環遲滯判斷：電量 ≥ 上限時禁止充電；電量 ≤ 上限 - 遲滯值時恢復充電
    public static func closedLoopInhibit(
        currentPercent: Int,
        targetLimit: Int,
        currentlyInhibited: Bool,
        hysteresisPercent: Int = 3
    ) -> Bool {
        if targetLimit >= 100 {
            return false
        }
        if currentPercent >= targetLimit {
            return true
        }
        if currentPercent <= (targetLimit - hysteresisPercent) {
            return false
        }
        return currentlyInhibited
    }

    /// - Parameters:
    ///   - currentPercent: 目前電量；讀取失敗為 nil（一律採失效安全：解除放電、恢復充電）
    ///   - chargeLimit: 使用者充電上限
    ///   - closedLoopEnabled: 是否由軟體閉迴路限充（Intel BCLM 機型由硬體限充，為 false）
    ///   - currentlyInhibited: 目前 SMC 充電抑制狀態
    ///   - holdActive: 暫停充電租約是否有效
    ///   - adapterDisabled: 目前是否處於主動放電
    public static func evaluate(
        currentPercent: Int?,
        chargeLimit: Int,
        closedLoopEnabled: Bool,
        currentlyInhibited: Bool,
        holdActive: Bool,
        adapterDisabled: Bool,
        hysteresisPercent: Int = 3
    ) -> Decision {
        var keepDischarging = false
        if adapterDisabled, let pct = currentPercent {
            keepDischarging = pct > max(min(chargeLimit, 100), dischargeFloorPercent)
        }

        let inhibit: Bool
        if holdActive {
            inhibit = true
        } else if !closedLoopEnabled {
            inhibit = false
        } else if keepDischarging {
            inhibit = currentlyInhibited
        } else if let pct = currentPercent {
            inhibit = closedLoopInhibit(
                currentPercent: pct,
                targetLimit: chargeLimit,
                currentlyInhibited: currentlyInhibited,
                hysteresisPercent: hysteresisPercent
            )
        } else {
            inhibit = false
        }
        return Decision(inhibitCharging: inhibit, adapterDisabled: keepDischarging)
    }
}
