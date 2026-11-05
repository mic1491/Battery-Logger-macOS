import SwiftUI
import AppKit

struct PreferencesSheet: View {
    @ObservedObject var model: BatteryModel
    @Environment(\.dismiss) private var dismiss
    var isStandaloneWindow: Bool = false
    @State private var selectedTab: PreferencesTab = .general

    var body: some View {
        HStack(spacing: 0) {
            preferencesSidebar
                .frame(width: 195)
                .background(VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow))

            Divider()

            VStack(spacing: 0) {
                // Header Bar
                HStack(alignment: .center) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selectedTab.color.opacity(0.18))
                                .frame(width: 30, height: 30)
                            Image(systemName: selectedTab.icon)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(selectedTab.color)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(selectedTab.rawValue)
                                .font(.title3.bold())
                            Text(selectedTab.subtitle)
                                .font(.caption2)
                                .foregroundStyle(Color.secondary)
                        }
                    }

                    Spacer()

                    Button("完成") {
                        if isStandaloneWindow {
                            BatteryLoggerAppDelegate.preferencesWindow?.close()
                        } else {
                            dismiss()
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.small)
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 12)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch selectedTab {
                        case .general:
                            generalTab
                        case .notifications:
                            notificationsTab
                        case .intelligence:
                            intelligenceTab
                        case .diagnostics:
                            diagnosticsTab
                        case .labs:
                            labsTab
                        }
                    }
                    .padding(22)
                }
            }
        }
        .frame(minWidth: 720, idealWidth: 780, minHeight: 560, idealHeight: 620)
    }

    @ViewBuilder
    private var preferencesSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.16))
                        .frame(width: 28, height: 28)
                    Image(systemName: "gearshape.2.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("偏好設定")
                        .font(.system(size: 13, weight: .bold))
                    Text("系統與功能微調")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(PreferencesTab.allCases) { tab in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedTab = tab
                            }
                        } label: {
                            HStack(spacing: 9) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selectedTab == tab ? tab.color : tab.color.opacity(0.15))
                                        .frame(width: 25, height: 25)
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(selectedTab == tab ? Color.white : tab.color)
                                }

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(tab.rawValue)
                                        .font(.system(size: 12.5, weight: selectedTab == tab ? .bold : .medium))
                                        .foregroundStyle(selectedTab == tab ? Color.primary : Color.primary.opacity(0.85))
                                    Text(tab.subtitle)
                                        .font(.system(size: 9))
                                        .foregroundStyle(selectedTab == tab ? Color.secondary : Color.secondary.opacity(0.7))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(selectedTab == tab ? Color.accentColor.opacity(0.14) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 6)
                    }
                }
                .padding(.vertical, 8)
            }

            Divider()

            HStack {
                Text(AppVersion.display)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Color.secondary.opacity(0.7))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    // MARK: - 1. General & Thermal Protection
    @ViewBuilder
    var generalTab: some View {
        GroupBox("一般與系統啟動") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("開機登入時自動於背景啟動", isOn: Binding(
                    get: { model.launchAtLoginEnabled },
                    set: { model.setLaunchAtLogin($0) }
                ))
                if model.launchAtLoginNeedsApproval {
                    Text("請在系統設定「一般」>「登入項目」中允許此 App。").font(.caption).foregroundStyle(.secondary)
                    Button("打開登入項目設定") { model.openLoginItemsSettings() }
                }

                Divider()

                Picker("介面語言 / Language", selection: Binding(
                    get: { LocalizationManager.shared.currentLanguage },
                    set: { LocalizationManager.shared.currentLanguage = $0 }
                )) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(4)
        }

        GroupBox("🌡️ 高溫過熱自動暫停充電與溫度閥值 (P2-3)") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("高溫暫停充電門檻：")
                        .font(.subheadline.bold())
                    Text(String(format: "%.1f°C", model.thermalProtectThresholdC))
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(Color.orange)
                    Spacer()
                    Text(String(format: "自動復充溫度：≤ %.1f°C (遲滯 -3.0°C)", model.thermalProtectThresholdC - 3.0))
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }

                Slider(value: $model.thermalProtectThresholdC, in: 33.0...40.0, step: 0.5) {
                    Text("高溫門檻")
                } minimumValueLabel: {
                    Text("33°C").font(.caption2)
                } maximumValueLabel: {
                    Text("40°C").font(.caption2)
                }

                Text("• 當插電且電池溫度達設定門檻（預設 35.0°C）時，智慧管家將自動發送 SMC 充電抑制指令暫停充電。\n• 待電池自然冷卻降低 3.0°C 後自動恢復溫和充電，徹底預防高溫高壓下電解液產氣鼓包。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }

        GroupBox("選單列（狀態列）樣式") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("顯示模式", selection: $model.menuBarDisplayMode) {
                    ForEach(MenuBarDisplayMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text("• 電池膠囊外框已動態跟隨 macOS 系統半透明風格（淺色 38% / 深色 48% 透光），柔和融入選單列。\n• 數字與 % 呈現純實體高對比字體，不帶任何彩度。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }

        GroupBox("軟體版本與自動更新 (Appcast XML / GitHub Releases)") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("目前版本：\(AppVersion.display) · \(model.isAppleSilicon ? "Apple Silicon (ARM64)" : "Intel (x86_64)")")
                            .font(.subheadline.bold())
                        if let msg = UpdateChecker.shared.statusMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(UpdateChecker.shared.hasUpdate ? Color.orange : Color.secondary)
                        } else {
                            Text("更新來源：Appcast XML 簽章源與 GitHub Releases (mic1491/Battery-Logger-macOS)")
                                .font(.caption2)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    Spacer()
                    if UpdateChecker.shared.isChecking {
                        ProgressView().controlSize(.small)
                    } else if UpdateChecker.shared.hasUpdate, let url = UpdateChecker.shared.downloadURL ?? UpdateChecker.shared.releaseURL {
                        Button("下載新版 DMG") {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.orange)
                        .controlSize(.small)
                    } else {
                        Button("檢查更新") {
                            UpdateChecker.shared.checkForUpdates(silent: false)
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(4)
        }
    }

    // MARK: - 2. Notifications
    @ViewBuilder
    var notificationsTab: some View {
        GroupBox("系統通知與警報") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("啟用系統原生通知橫幅 (UNUserNotificationCenter)", isOn: $model.notificationsEnabled)
                    .onChange(of: model.notificationsEnabled) { enabled in
                        if enabled { BatteryNotificationManager.shared.requestAuthorization() }
                    }
                if model.notificationsEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("達到保護上限時通知（如 85% / 90%）", isOn: $model.notifyOnLimitReached)
                        Toggle("電池高溫警報（溫度 ≥ \(String(format: "%.1f°C", model.thermalProtectThresholdC)) 預防鼓包）", isOn: $model.notifyOnHighTemp)
                        Toggle("低電量預警（電量 ≤ 20% 避免過度放電）", isOn: $model.notifyOnLowBattery)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        GroupBox("進階跨裝置與智慧插座通知") {
            VStack(alignment: .leading, spacing: 6) {
                Text("iPhone iMessage 充電完成推播、HomeKit / HTTP 智慧插座斷電連動、語音播報與桌面懸浮精靈已收納至「🧪 實驗室 (Labs)」分頁。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("前往「🧪 實驗室」分頁設定") {
                    selectedTab = .labs
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(4)
        }
    }
}
