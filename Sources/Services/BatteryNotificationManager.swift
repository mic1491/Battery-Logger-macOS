import SwiftUI
import AppKit
import Foundation
import UserNotifications

/// 系統原生通知管理中心（全面採用 UNUserNotificationCenter，取代舊版 AppleScript 通知）
@MainActor
final class BatteryNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = BatteryNotificationManager()

    enum Category: String, CaseIterable {
        case chargeLimit = "BATTERY_CATEGORY_CHARGE_LIMIT"
        case thermal = "BATTERY_CATEGORY_THERMAL"
        case sleepGuardian = "BATTERY_CATEGORY_SLEEP_GUARDIAN"
        case powerAnomaly = "BATTERY_CATEGORY_POWER_ANOMALY"
        case general = "BATTERY_CATEGORY_GENERAL"
    }

    private var lastNotifiedLimit: Int?
    private var lastNotifiedHighTemp: Bool = false
    private var lastNotifiedLowBattery: Bool = false
    private var isConfigured = false

    private override init() {
        super.init()
    }

    func configure() {
        guard !isConfigured else { return }
        isConfigured = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let openAction = UNNotificationAction(
            identifier: "ACTION_OPEN_DASHBOARD",
            title: "開啟主視窗",
            options: [.foreground]
        )

        let categories = Set(Category.allCases.map { cat in
            UNNotificationCategory(
                identifier: cat.rawValue,
                actions: [openAction],
                intentIdentifiers: [],
                options: []
            )
        })
        center.setNotificationCategories(categories)
        requestAuthorization()
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    nonisolated static func post(
        title: String,
        body: String,
        category: Category = .general,
        identifier: String? = nil,
        critical: Bool = false
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category.rawValue
        content.sound = critical ? .defaultCritical : .default

        let reqId = identifier ?? "battery_logger_\(UUID().uuidString)"
        let req = UNNotificationRequest(identifier: reqId, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    func checkAndNotify(snapshot: BatterySnapshot, limit: Int?, enabled: Bool, onLimit: Bool, onTemp: Bool, onLow: Bool) {
        guard enabled else { return }

        // 1. Charge limit reached
        if onLimit, let limit, let pct = snapshot.percent, snapshot.externalPower == true {
            if pct >= limit && lastNotifiedLimit != limit {
                lastNotifiedLimit = limit
                Self.post(
                    title: "⚡️ 已達充電上限（\(limit)%）",
                    body: "Mac 目前電量已達保護上限 \(limit)%，系統已自動限制充電以保護電芯壽命。",
                    category: .chargeLimit,
                    identifier: "limit_reached_\(limit)"
                )
            } else if pct < limit - 3 {
                lastNotifiedLimit = nil
            }
        }

        // 2. High temperature warning
        if onTemp, let temp = snapshot.temperature {
            if temp >= 37.0 && !lastNotifiedHighTemp {
                lastNotifiedHighTemp = true
                Self.post(
                    title: "🔥 電池溫度偏高警報（\(String(format: "%.1f", temp))°C）",
                    body: "高溫會加速鋰電池老化與電解液分解，建議暫停重負載運算或將 Mac 移至通風處降溫。",
                    category: .thermal,
                    identifier: "temp_high",
                    critical: true
                )
            } else if temp <= 34.0 {
                lastNotifiedHighTemp = false
            }
        }

        // 3. Low battery warning
        if onLow, let pct = snapshot.percent, snapshot.externalPower == false {
            if pct <= 20 && !lastNotifiedLowBattery {
                lastNotifiedLowBattery = true
                Self.post(
                    title: "🪫 電池電量過低（\(pct)%）",
                    body: "電量已進入 20% 深度放電陡坡，建議儘速連接電源供應器以延長電池循環壽命。",
                    category: .general,
                    identifier: "low_battery"
                )
            } else if pct > 25 || snapshot.externalPower == true {
                lastNotifiedLowBattery = false
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            BatteryLoggerAppDelegate.showMainWindow()
        }
        completionHandler()
    }
}
