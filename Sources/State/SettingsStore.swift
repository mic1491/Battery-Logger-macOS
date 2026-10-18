import Foundation

/// 集中管理所有 UserDefaults 偏好設定存取（消除散落各處的硬編碼 Key）
public enum SettingsStore {
    private static var defaults: UserDefaults { .standard }

    public static var userTargetLimit: Int {
        get {
            let v = defaults.integer(forKey: "userTargetLimit")
            return (v >= 70 && v <= 100) ? v : 85
        }
        set { defaults.set(newValue, forKey: "userTargetLimit") }
    }

    public static var menuBarDisplayModeRaw: String {
        get { defaults.string(forKey: "menuBarDisplayMode") ?? MenuBarDisplayMode.iconAndPercent.rawValue }
        set { defaults.set(newValue, forKey: "menuBarDisplayMode") }
    }

    static var menuBarDisplayMode: MenuBarDisplayMode {
        get { MenuBarDisplayMode(rawValue: menuBarDisplayModeRaw) ?? .iconAndPercent }
        set { menuBarDisplayModeRaw = newValue.rawValue }
    }

    public static var notificationsEnabled: Bool {
        get { defaults.object(forKey: "notificationsEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notificationsEnabled") }
    }

    public static var notifyOnLimitReached: Bool {
        get { defaults.object(forKey: "notifyOnLimitReached") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notifyOnLimitReached") }
    }

    public static var notifyOnHighTemp: Bool {
        get { defaults.object(forKey: "notifyOnHighTemp") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notifyOnHighTemp") }
    }

    public static var notifyOnLowBattery: Bool {
        get { defaults.object(forKey: "notifyOnLowBattery") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notifyOnLowBattery") }
    }

    public static var buddyLocked: Bool {
        get { defaults.bool(forKey: "buddyLocked") }
        set { defaults.set(newValue, forKey: "buddyLocked") }
    }

    public static var autoShowBuddyOnLaunch: Bool {
        get { defaults.object(forKey: "autoShowBuddyOnLaunch") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "autoShowBuddyOnLaunch") }
    }

    public static var buddySkinRaw: String {
        get { defaults.string(forKey: "buddySkin") ?? BuddySkin.classic.rawValue }
        set { defaults.set(newValue, forKey: "buddySkin") }
    }

    static var buddySkin: BuddySkin {
        get { BuddySkin(rawValue: buddySkinRaw) ?? .classic }
        set { buddySkinRaw = newValue.rawValue }
    }

    public static var edgeDockingEnabled: Bool {
        get { defaults.object(forKey: "buddyEdgeDocking") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "buddyEdgeDocking") }
    }

    public static var notifyIPhoneViaIMessage: Bool {
        get { defaults.bool(forKey: "notifyIPhoneViaIMessage") }
        set { defaults.set(newValue, forKey: "notifyIPhoneViaIMessage") }
    }

    public static var iPhoneIMessageTarget: String {
        get { defaults.string(forKey: "iPhoneIMessageTarget") ?? "" }
        set { defaults.set(newValue, forKey: "iPhoneIMessageTarget") }
    }

    public static var iPhoneNotifyThresholdRaw: String {
        get { defaults.string(forKey: "iPhoneNotifyThreshold") ?? IPhoneNotifyThreshold.atLimit.rawValue }
        set { defaults.set(newValue, forKey: "iPhoneNotifyThreshold") }
    }

    static var iPhoneNotifyThreshold: IPhoneNotifyThreshold {
        get { IPhoneNotifyThreshold(rawValue: iPhoneNotifyThresholdRaw) ?? .atLimit }
        set { iPhoneNotifyThresholdRaw = newValue.rawValue }
    }

    public static var voicePromptEnabled: Bool {
        get { defaults.object(forKey: "voicePromptEnabled") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "voicePromptEnabled") }
    }

    public static var rogueVampireDetectionEnabled: Bool {
        get { defaults.object(forKey: "rogueVampireDetectionEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "rogueVampireDetectionEnabled") }
    }

    public static var calendarOutingPredictionEnabled: Bool {
        get { defaults.object(forKey: "calendarOutingPredictionEnabled") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "calendarOutingPredictionEnabled") }
    }

    public static var thermalProtectThresholdC: Double {
        get {
            let v = defaults.double(forKey: "thermalProtectThresholdC")
            return (v >= 33.0 && v <= 42.0) ? v : 35.0
        }
        set { defaults.set(min(42.0, max(33.0, newValue)), forKey: "thermalProtectThresholdC") }
    }

    public static var sailingModeEnabled: Bool {
        get { defaults.bool(forKey: "sailingModeEnabled") }
        set { defaults.set(newValue, forKey: "sailingModeEnabled") }
    }

    public static var sailingBuffer: Int {
        get {
            let v = defaults.integer(forKey: "sailingBuffer")
            return v == 0 ? 5 : v
        }
        set { defaults.set(newValue, forKey: "sailingBuffer") }
    }

    public static var lastCalibrationDate: Date? {
        get {
            let ts = defaults.double(forKey: "lastCalibrationDateTs")
            return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        }
        set {
            if let d = newValue {
                defaults.set(d.timeIntervalSince1970, forKey: "lastCalibrationDateTs")
            } else {
                defaults.removeObject(forKey: "lastCalibrationDateTs")
            }
        }
    }

    public static var departureScheduleEnabled: Bool {
        get { defaults.bool(forKey: "departureScheduleEnabled") }
        set { defaults.set(newValue, forKey: "departureScheduleEnabled") }
    }

    public static var departureTimeString: String {
        get { defaults.string(forKey: "departureTimeString") ?? "08:30" }
        set { defaults.set(newValue, forKey: "departureTimeString") }
    }

    public static var smartPlugWebhookEnabled: Bool {
        get { defaults.bool(forKey: "smartPlugWebhookEnabled") }
        set { defaults.set(newValue, forKey: "smartPlugWebhookEnabled") }
    }

    public static var smartPlugTurnOffUrl: String {
        get { defaults.string(forKey: "smartPlugTurnOffUrl") ?? "" }
        set { defaults.set(newValue, forKey: "smartPlugTurnOffUrl") }
    }

    public static var smartPlugTurnOnUrl: String {
        get { defaults.string(forKey: "smartPlugTurnOnUrl") ?? "" }
        set { defaults.set(newValue, forKey: "smartPlugTurnOnUrl") }
    }

    public static var dockModeEnabled: Bool {
        get { defaults.object(forKey: "dockModeEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "dockModeEnabled") }
    }

    public static var autoLowPowerModeEnabled: Bool {
        get { defaults.object(forKey: "autoLowPowerModeEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoLowPowerModeEnabled") }
    }
}
