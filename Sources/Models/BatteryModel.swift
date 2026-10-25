import AppKit
import Foundation
import IOKit.ps
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

@MainActor
final class BatteryModel: ObservableObject {
    @Published var snapshot = BatterySnapshot()
    @Published var recording = false
    @Published var logPath = "尚未開始記錄"
    @Published var processInfo = "程序耗電需用「活動監視器」查看；詳情見下方說明。"
    @Published var errorMessage: String?
    @Published var compareResult: String?
    @Published var comparisonFileA = ""
    @Published var comparisonFileB = ""
    @Published var launchAtLoginEnabled = false
    @Published var launchAtLoginNeedsApproval = false
    @Published var launchAtLoginMessage: String?
    @Published var chargeLimit: Int? = 100
    @Published var userTargetLimit: Int = 85
    @Published var isSettingLimit = false
    @Published var limitMessage: String?
    @Published var smartAutoPilot = true
    @Published var boostModeActive = false
    @Published var thermalThrottleActive = false
    @Published var smartStatusTip: String?
    @Published var isAppleSilicon: Bool = false

    var displayChargeLimit: Int { userTargetLimit }

    var displayChargeLimitBadge: String? {
        if isSailingPaused { return "⛵️ 航行中" }
        if isDischargeOnACActive { return "🔻 放電中" }
        return userTargetLimit < 100 ? "🛡️ 旁路保護" : nil
    }

    @Published var menuBarDisplayMode: MenuBarDisplayMode { didSet { SettingsStore.menuBarDisplayMode = menuBarDisplayMode } }
    @Published var notificationsEnabled: Bool { didSet { SettingsStore.notificationsEnabled = notificationsEnabled } }
    @Published var notifyOnLimitReached: Bool { didSet { SettingsStore.notifyOnLimitReached = notifyOnLimitReached } }
    @Published var notifyOnHighTemp: Bool { didSet { SettingsStore.notifyOnHighTemp = notifyOnHighTemp } }
    @Published var notifyOnLowBattery: Bool { didSet { SettingsStore.notifyOnLowBattery = notifyOnLowBattery } }
    @Published var buddyLocked: Bool { didSet { SettingsStore.buddyLocked = buddyLocked } }
    @Published var autoShowBuddyOnLaunch: Bool { didSet { SettingsStore.autoShowBuddyOnLaunch = autoShowBuddyOnLaunch } }
    @Published var buddySkin: BuddySkin { didSet { SettingsStore.buddySkin = buddySkin } }
    @Published var edgeDockingEnabled: Bool { didSet { SettingsStore.edgeDockingEnabled = edgeDockingEnabled } }
    @Published var notifyIPhoneViaIMessage: Bool { didSet { SettingsStore.notifyIPhoneViaIMessage = notifyIPhoneViaIMessage } }
    @Published var iPhoneIMessageTarget: String { didSet { SettingsStore.iPhoneIMessageTarget = iPhoneIMessageTarget } }
    @Published var iPhoneNotifyThreshold: IPhoneNotifyThreshold { didSet { SettingsStore.iPhoneNotifyThreshold = iPhoneNotifyThreshold } }
    @Published var isTestingIMessage = false
    @Published var iMessageTestResult: (isSuccess: Bool, message: String)?

    @Published var voicePromptEnabled: Bool { didSet { SettingsStore.voicePromptEnabled = voicePromptEnabled } }
    @Published var rogueVampireDetectionEnabled: Bool { didSet { SettingsStore.rogueVampireDetectionEnabled = rogueVampireDetectionEnabled } }
    @Published var calendarOutingPredictionEnabled: Bool { didSet { SettingsStore.calendarOutingPredictionEnabled = calendarOutingPredictionEnabled } }
    @Published var topEnergyVampires: [EnergyVampireApp] = []
    @Published var isRogueDrainAlert = false
    @Published var rogueDrainWatts: Double = 0.0
    @Published var calendarOutingAlert: CalendarOutingAlert?
    @Published var lastSleepReport: SleepGuardianReport?
    @Published var isSystemSleeping = false

    @Published var geminiAiQuery: String = ""
    @Published var geminiAiResponse: String?
    @Published var isGeminiQuerying = false
    @Published var geminiChatHistory: [(isUser: Bool, text: String)] = []

    @Published var sailingModeEnabled: Bool { didSet { SettingsStore.sailingModeEnabled = sailingModeEnabled } }
    @Published var sailingBuffer: Int { didSet { SettingsStore.sailingBuffer = sailingBuffer } }
    @Published var isSailingPaused = false
    @Published var isDischargeOnACActive = false
    @Published var lastCalibrationDate: Date?
    @Published var isCalibrating = false
    @Published var calibrationStep: Int = 0

    var daysSinceLastCalibration: Int? {
        guard let last = lastCalibrationDate else { return nil }
        return max(0, Int(Date().timeIntervalSince(last) / 86400))
    }

    var isCalibrationDue: Bool { (daysSinceLastCalibration ?? 0) >= 60 }

    var calibrationDueMessage: String {
        if let days = daysSinceLastCalibration {
            return "距上次校準已 \(days) 天（若感覺電量顯示有跳趴漂移，可執行校準重置基準線）"
        }
        return "晶片目前由系統自動維護基準線（若感覺電量跳趴可手動執行校準）"
    }

    @Published var departureScheduleEnabled: Bool { didSet { SettingsStore.departureScheduleEnabled = departureScheduleEnabled } }
    @Published var departureTimeString: String { didSet { SettingsStore.departureTimeString = departureTimeString } }
    @Published var smartPlugWebhookEnabled: Bool { didSet { SettingsStore.smartPlugWebhookEnabled = smartPlugWebhookEnabled } }
    @Published var smartPlugTurnOffUrl: String { didSet { SettingsStore.smartPlugTurnOffUrl = smartPlugTurnOffUrl } }
    @Published var smartPlugTurnOnUrl: String { didSet { SettingsStore.smartPlugTurnOnUrl = smartPlugTurnOnUrl } }

    @Published var dockModeEnabled: Bool { didSet { SettingsStore.dockModeEnabled = dockModeEnabled } }
    @Published var thermalProtectThresholdC: Double { didSet { SettingsStore.thermalProtectThresholdC = thermalProtectThresholdC } }
    @Published var isDockModeEngaged = false
    @Published var isLaunchDaemonInstalled = false
    @Published var isPrivilegedHelperInstalled = false
    @Published var cellSwellWarningActive = false
    @Published var autoLowPowerModeEnabled: Bool { didSet { SettingsStore.autoLowPowerModeEnabled = autoLowPowerModeEnabled } }
    @Published var isLowPowerModeActive = false
    @Published var isDeepSleepModeActive = false
    @Published var sessionStartTime = Date()
    @Published var healthHistory: [BatteryDailyHealthRecord] = []

    var timer: Timer?
    var refreshTimer: Timer?
    var iopsRunLoopSource: CFRunLoopSource?
    var systemDetails: SystemDetails?
    let csvLogger = CSVSessionLogger()
    var sleepObserver: NSObjectProtocol?
    var wakeObserver: NSObjectProtocol?
    var lastNotifiedPct: Int?
    var lastObservedOnAC: Bool?
    var lastThermalThrottleTime: Date?
    var appliedChargeIntent: ChargeIntent?
    var notifiedIPhoneThresholds: Set<Int> = []
    var sleepStartTime: Date?
    var sleepStartPct: Int?
    var sleepStartTemp: Double?
    var lastVampireScanTime: Date?
    var lastAnnouncedACState: Bool?
    var lastAnnouncedLimitReached: Int?
    var lastAnnouncedLowBattery = false

    init() {
        self.menuBarDisplayMode = SettingsStore.menuBarDisplayMode
        self.notificationsEnabled = SettingsStore.notificationsEnabled
        self.notifyOnLimitReached = SettingsStore.notifyOnLimitReached
        self.notifyOnHighTemp = SettingsStore.notifyOnHighTemp
        self.notifyOnLowBattery = SettingsStore.notifyOnLowBattery
        self.buddyLocked = SettingsStore.buddyLocked
        self.autoShowBuddyOnLaunch = SettingsStore.autoShowBuddyOnLaunch
        self.buddySkin = SettingsStore.buddySkin
        self.edgeDockingEnabled = SettingsStore.edgeDockingEnabled
        self.notifyIPhoneViaIMessage = SettingsStore.notifyIPhoneViaIMessage
        self.iPhoneIMessageTarget = SettingsStore.iPhoneIMessageTarget
        self.iPhoneNotifyThreshold = SettingsStore.iPhoneNotifyThreshold
        self.voicePromptEnabled = SettingsStore.voicePromptEnabled
        self.rogueVampireDetectionEnabled = SettingsStore.rogueVampireDetectionEnabled
        self.calendarOutingPredictionEnabled = SettingsStore.calendarOutingPredictionEnabled
        self.sailingModeEnabled = SettingsStore.sailingModeEnabled
        self.sailingBuffer = SettingsStore.sailingBuffer
        self.lastCalibrationDate = SettingsStore.lastCalibrationDate
        self.departureScheduleEnabled = SettingsStore.departureScheduleEnabled
        self.departureTimeString = SettingsStore.departureTimeString
        self.smartPlugWebhookEnabled = SettingsStore.smartPlugWebhookEnabled
        self.smartPlugTurnOffUrl = SettingsStore.smartPlugTurnOffUrl
        self.smartPlugTurnOnUrl = SettingsStore.smartPlugTurnOnUrl
        self.dockModeEnabled = SettingsStore.dockModeEnabled
        self.thermalProtectThresholdC = SettingsStore.thermalProtectThresholdC
        self.autoLowPowerModeEnabled = SettingsStore.autoLowPowerModeEnabled
        self.userTargetLimit = SettingsStore.userTargetLimit
        self.isAppleSilicon = SystemInfoReader.isAppleSilicon

        BatteryTelemetryReader.cpuTemperatureProvider = {
            var value: Double = 0
            return (BatteryLoggerReadCPUTemperature(&value) == 1 && value.isFinite && (0...120).contains(value)) ? value : nil
        }
        BatteryTelemetryReader.chargeLimitProvider = {
            var smcLimit: Int32 = 0
            return (BatteryLoggerReadChargeLimit(&smcLimit) == 1 && (50...100).contains(smcLimit)) ? Int(smcLimit) : nil
        }

        HelperClient.shared.refreshStatus()
        self.isLaunchDaemonInstalled = HelperClient.shared.isDaemonEnabled
        self.isPrivilegedHelperInstalled = HelperClient.shared.isDaemonEnabled
        self.healthHistory = HealthHistoryStore.load()
        syncLaunchAtLoginStatus()
        checkDeepSleepModeStatus()
        refresh()
        Task { @MainActor in
            await HelperClient.shared.migrateLegacyPrivilegedArtifactsIfNeeded()
            self.isLaunchDaemonInstalled = HelperClient.shared.isDaemonEnabled
            self.isPrivilegedHelperInstalled = HelperClient.shared.isDaemonEnabled
            self.applyChargeIntent(force: true)
        }
        checkCalendarOutings()
        setupObserversAndTimers()
        if autoShowBuddyOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { BatteryLoggerAppDelegate.toggleBuddyWindow(model: self) }
        }
    }

    deinit {
        refreshTimer?.invalidate()
        if let iopsRunLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), iopsRunLoopSource, .commonModes) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    func setupObserversAndTimers() {
        let center = NSWorkspace.shared.notificationCenter
        sleepObserver = center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.recordPowerEvent("sleep")
                self?.handleSleepStart()
            }
        }
        wakeObserver = center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.recordPowerEvent("wake")
                self?.handleSleepWake()
                self?.refresh()
                self?.reassertChargeLimitOnWake()
                self?.checkCalendarOutings()
            }
        }
        startFallbackRefreshTimerIfNeeded()
        let loopSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let model = Unmanaged<BatteryModel>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in model.refresh() }
        }, Unmanaged.passUnretained(self).toOpaque())
        if let loopSource = loopSource?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
            self.iopsRunLoopSource = loopSource
        }
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in self?.objectWillChange.send() }
    }

    func startFallbackRefreshTimerIfNeeded() {
        guard refreshTimer == nil else { return }
        let fallbackTimer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        fallbackTimer.tolerance = 5.0
        RunLoop.main.add(fallbackTimer, forMode: .common)
        refreshTimer = fallbackTimer
    }

    func reassertChargeLimitOnWake() {
        applyChargeIntent(force: true)
        if isDischargeOnACActive { Task { _ = await HelperClient.shared.setForceDischargeOnAC(true) } } // Helper 入睡時會暫停放電
    }

    func refresh() {
        guard !isSystemSleeping else { return }
        let needsSystemDetails = systemDetails == nil
        Task.detached(priority: .utility) {
            let details = needsSystemDetails ? SystemInfoReader.readSystemDetails() : nil
            let result = Self.readBatterySnapshot()
            await MainActor.run {
                if let details { self.systemDetails = details }
                var updated = result
                if let details = self.systemDetails {
                    updated.model = details.model
                    updated.processor = details.processor
                    updated.memory = details.memory
                    updated.macOS = details.macOS
                    updated.build = details.build
                    updated.condition = details.condition
                }
                let changed = self.snapshot.percent != updated.percent ||
                              self.snapshot.charging != updated.charging ||
                              self.snapshot.externalPower != updated.externalPower
                self.snapshot = updated
                self.chargeLimit = updated.chargeLimit
                self.applySmartGovernor(snapshot: updated)
                self.checkLimitNotifications(snapshot: updated)
                self.checkIPhoneNotifications(snapshot: updated)
                self.healthHistory = HealthHistoryStore.recordDailySample(snapshot: updated, existing: self.healthHistory)
                self.checkEnergyVampires(snapshot: updated)
                self.triggerVoicePrompts(snapshot: updated)

                let isPlugged = updated.externalPower == true
                AdaptiveOptimizerService.shared.recordSample(isPlugged: isPlugged)
                let remainingWh = (Double(updated.percent ?? 50) / 100.0) * (Double(updated.fullCapacity ?? 5000) * 0.0114)
                PowerAnomalyDetector.shared.evaluate(dischargeWatts: updated.dischargeWatts, remainingWh: remainingWh, batteryPercent: updated.percent)
                ElectrochemicalModelService.shared.update(rawSOH: updated.healthPercent, temperatureC: updated.temperature, batteryPercent: updated.percent, isPlugged: isPlugged)
                ContextualBatteryPredictor.shared.update(currentWatts: updated.dischargeWatts, remainingWh: remainingWh, batteryPercent: updated.percent)
                BatteryNotificationManager.shared.checkAndNotify(
                    snapshot: updated, limit: self.displayChargeLimit, enabled: self.notificationsEnabled,
                    onLimit: self.notifyOnLimitReached, onTemp: self.notifyOnHighTemp, onLow: self.notifyOnLowBattery
                )
                self.checkCalibrationNotification()
                if changed { WidgetCenter.shared.reloadAllTimelines() }
            }
        }
    }

    nonisolated static func readBatterySnapshot() -> BatterySnapshot {
        BatteryTelemetryReader.readSnapshot()
    }

    nonisolated static func postNotification(title: String, body: String) {
        BatteryNotificationManager.post(title: title, body: body)
    }
}
