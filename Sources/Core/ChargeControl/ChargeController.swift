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
}
