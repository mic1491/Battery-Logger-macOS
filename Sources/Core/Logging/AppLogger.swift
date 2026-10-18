import Foundation
import os

/// 統一系統日誌封裝（取代散落的 print，支援 Console.app 子系統過濾）
public enum AppLogger {
    public static let subsystem = "local.codex.batterylogger"

    public static let telemetry = Logger(subsystem: subsystem, category: "Telemetry")
    public static let chargeControl = Logger(subsystem: subsystem, category: "ChargeControl")
    public static let sleep = Logger(subsystem: subsystem, category: "SleepGuardian")
    public static let storage = Logger(subsystem: subsystem, category: "Storage")
    public static let helper = Logger(subsystem: subsystem, category: "HelperXPC")
    public static let ai = Logger(subsystem: subsystem, category: "GeminiAI")
}
