import Foundation

public enum BatteryHelperConstants {
    public static let machServiceName = "local.codex.batterylogger.helper"
    public static let daemonPlistName = "local.codex.batterylogger.helper.plist"
    public static let appBundleIdentifier = "local.codex.batterylogger.v2"
    public static let stateDirectoryPath = "/Library/Application Support/BatteryLogger"
    public static let stateFilePath = "/Library/Application Support/BatteryLogger/helper-state.json"
}

public struct HelperPersistedState: Codable, Sendable {
    public var chargeLimit: Int
    public var chargingInhibited: Bool?
    public var adapterDisabled: Bool?
    public var tcpKeepAliveOnBattery: Bool?
    /// 暫停充電鎖（如高溫保護）租約到期時間；nil 表示無暫停鎖
    public var inhibitHoldExpiresAt: Date?
    public var updatedAt: Date

    public init(
        chargeLimit: Int = 85,
        chargingInhibited: Bool? = nil,
        adapterDisabled: Bool? = nil,
        tcpKeepAliveOnBattery: Bool? = nil,
        inhibitHoldExpiresAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.chargeLimit = chargeLimit
        self.chargingInhibited = chargingInhibited
        self.adapterDisabled = adapterDisabled
        self.tcpKeepAliveOnBattery = tcpKeepAliveOnBattery
        self.inhibitHoldExpiresAt = inhibitHoldExpiresAt
        self.updatedAt = updatedAt
    }
}

@objc public protocol BatteryHelperProtocol {
    func readChargeLimit(reply: @escaping (Int, String?) -> Void)
    func setChargeLimit(_ percent: Int, reply: @escaping (Bool, String?) -> Void)
    func setChargingInhibited(_ inhibit: Bool, reply: @escaping (Bool, String?) -> Void)
    func setAdapterDisabled(_ disabled: Bool, reply: @escaping (Bool, String?) -> Void)
    func setTCPKeepAliveOnBattery(_ enabled: Bool, reply: @escaping (Bool, String?) -> Void)
    func setLowPowerMode(_ enabled: Bool, reply: @escaping (Bool, String?) -> Void)
    func helperVersion(reply: @escaping (String) -> Void)
}
