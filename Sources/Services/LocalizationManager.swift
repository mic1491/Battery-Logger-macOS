import SwiftUI
import Foundation

// MARK: - 支援語系定義 (Supported Languages)

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case zhHant = "zh-Hant"
    case en = "en"
    case ja = "ja"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "🌐 跟隨系統預設 (System Default)"
        case .zhHant: return "🇹🇼 繁體中文 (Traditional Chinese)"
        case .en: return "🇺🇸 English"
        case .ja: return "🇯🇵 日本語 (Japanese)"
        }
    }
}

// MARK: - 國際化語系管理器 (Localization Manager)

@MainActor
public final class LocalizationManager: ObservableObject {
    public static let shared = LocalizationManager()

    @Published public var currentLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: "appSelectedLanguage")
            updateActiveBundle()
        }
    }

    private var activeBundle: Bundle = .main

    private init() {
        let saved = UserDefaults.standard.string(forKey: "appSelectedLanguage") ?? AppLanguage.system.rawValue
        self.currentLanguage = AppLanguage(rawValue: saved) ?? .system
        updateActiveBundle()
    }

    private func updateActiveBundle() {
        let code: String
        switch currentLanguage {
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "zh-Hant"
            if preferred.hasPrefix("en") {
                code = "en"
            } else if preferred.hasPrefix("ja") {
                code = "ja"
            } else {
                code = "zh-Hant"
            }
        case .zhHant:
            code = "zh-Hant"
        case .en:
            code = "en"
        case .ja:
            code = "ja"
        }

        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            self.activeBundle = bundle
        } else {
            self.activeBundle = .main
        }
    }

    /// 取得翻譯文字（優先查詢內建高精度字典，其次查詢 .strings 資源檔）
    public func tr(_ key: String, _ args: CVarArg...) -> String {
        let targetCode: String
        switch currentLanguage {
        case .system:
            let pref = Locale.preferredLanguages.first ?? "zh-Hant"
            targetCode = pref.hasPrefix("en") ? "en" : (pref.hasPrefix("ja") ? "ja" : "zh-Hant")
        case .zhHant:
            targetCode = "zh-Hant"
        case .en:
            targetCode = "en"
        case .ja:
            targetCode = "ja"
        }

        let format: String
        if let dict = builtinTranslations[targetCode], let val = dict[key] {
            format = val
        } else {
            let str = activeBundle.localizedString(forKey: key, value: nil, table: nil)
            if str != key {
                format = str
            } else if let fallback = builtinTranslations["zh-Hant"]?[key] {
                format = fallback
            } else {
                format = key
            }
        }

        if args.isEmpty {
            if key == "APP_SUBTITLE" && format.contains("%@") {
                return String(format: format, AppVersion.display)
            }
            return format
        } else {
            return String(format: format, arguments: args)
        }
    }

    // MARK: - 內建多國語言高精字典 (Built-in High-Accuracy Dictionaries)
    private let builtinTranslations: [String: [String: String]] = [
        "zh-Hant": [
            "TAB_OVERVIEW": "⚡️ 能源概覽",
            "TAB_INTELLIGENCE": "🧠 智能守護與 AI",
            "TAB_DIAGNOSTICS": "🔬 深度技術與分析",
            "APP_TITLE": "Mac 電池耗電記錄器",
            "APP_SUBTITLE": "%@ · 開發者：Matt",
            "BTN_PREFERENCES": "偏好設定",
            "BTN_GUIDE": "指南",
            "BTN_REFRESH": "重新整理",
            "METRIC_CHARGE_W": "電池端充電功率",
            "METRIC_DISCHARGE_W": "即時放電功率",
            "METRIC_LOG_STATUS": "記錄狀態",
            "METRIC_LOGGING": "記錄中 · 每 10 秒",
            "METRIC_NOT_LOGGING": "未記錄",
            "METRIC_CPU_TEMP": "CPU 溫度",
            "CHARGE_LIMIT_HARDWARE": "硬體充電限制",
            "DEEP_CHECK": "深度體檢",
            "PERIPHERALS_TITLE": "藍牙周邊配件電量",
            "CALIBRATION_RECOMMENDATION": "庫侖計精度校準建議",
            "CALIBRATION_SUBTITLE": "消弭虛電與跳電誤差",
            "BTN_START_CALIBRATION": "開始校準引導",
            "BTN_WEEKLY_REPORT": "每週 AI 健檢週報",
            "LANGUAGE_SELECTOR": "介面語言 (Language)"
        ],
        "en": [
            "TAB_OVERVIEW": "⚡️ Overview",
            "TAB_INTELLIGENCE": "🧠 AI & Smart Defense",
            "TAB_DIAGNOSTICS": "🔬 Deep Diagnostics",
            "APP_TITLE": "Mac Battery Logger",
            "APP_SUBTITLE": "%@ · Dev: Matt",
            "BTN_PREFERENCES": "Preferences",
            "BTN_GUIDE": "Guide",
            "BTN_REFRESH": "Refresh",
            "METRIC_CHARGE_W": "Charging Wattage",
            "METRIC_DISCHARGE_W": "Discharge Rate",
            "METRIC_LOG_STATUS": "Logging Status",
            "METRIC_LOGGING": "Logging · Every 10s",
            "METRIC_NOT_LOGGING": "Idle",
            "METRIC_CPU_TEMP": "CPU Temp",
            "CHARGE_LIMIT_HARDWARE": "Hardware Limit",
            "DEEP_CHECK": "Deep Check",
            "PERIPHERALS_TITLE": "Bluetooth Peripherals Battery",
            "CALIBRATION_RECOMMENDATION": "Fuel Gauge Calibration Recommended",
            "CALIBRATION_SUBTITLE": "Eliminate virtual drift & jump errors",
            "BTN_START_CALIBRATION": "Start Calibration",
            "BTN_WEEKLY_REPORT": "Weekly AI Health Report",
            "LANGUAGE_SELECTOR": "Interface Language"
        ],
        "ja": [
            "TAB_OVERVIEW": "⚡️ エネルギー概要",
            "TAB_INTELLIGENCE": "🧠 AI・スマート保護",
            "TAB_DIAGNOSTICS": "🔬 詳細診断",
            "APP_TITLE": "Mac バッテリーロガー",
            "APP_SUBTITLE": "%@ · 開発者: Matt",
            "BTN_PREFERENCES": "環境設定",
            "BTN_GUIDE": "ガイド",
            "BTN_REFRESH": "更新",
            "METRIC_CHARGE_W": "充電電力",
            "METRIC_DISCHARGE_W": "放電レート",
            "METRIC_LOG_STATUS": "記録ステータス",
            "METRIC_LOGGING": "記録中 · 10秒ごと",
            "METRIC_NOT_LOGGING": "未記録",
            "METRIC_CPU_TEMP": "CPU 温度",
            "CHARGE_LIMIT_HARDWARE": "ハードウェア充電上限",
            "DEEP_CHECK": "詳細診断",
            "PERIPHERALS_TITLE": "Bluetooth 周辺機器バッテリー",
            "CALIBRATION_RECOMMENDATION": "残量計キャリブレーション推奨",
            "CALIBRATION_SUBTITLE": "バッテリードリフトと急変誤差を解消",
            "BTN_START_CALIBRATION": "キャリブレーション開始",
            "BTN_WEEKLY_REPORT": "週間AI健康診断レポート",
            "LANGUAGE_SELECTOR": "言語設定 (Language)"
        ]
    ]
}

// MARK: - 便利全域呼叫函數 (Global tr helper)

@MainActor
public func tr(_ key: String) -> String {
    LocalizationManager.shared.tr(key)
}

@MainActor
public extension String {
    var localized: String {
        LocalizationManager.shared.tr(self)
    }
}
