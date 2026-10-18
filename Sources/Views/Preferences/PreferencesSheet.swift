import SwiftUI
import AppKit

struct PreferencesSheet: View {
    @ObservedObject var model: BatteryModel
    @Environment(\.dismiss) private var dismiss
    var isStandaloneWindow: Bool = false
    @State private var selectedTab: PreferencesTab = .general

    var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "gearshape.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("偏好設定")
                        .font(.headline)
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
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // Segmented Tab Picker
            Picker("偏好設定分頁", selection: $selectedTab) {
                ForEach(PreferencesTab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)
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
                    }
                }
                .padding(18)
            }
        }
        .frame(minWidth: 560, idealWidth: 600, minHeight: 520, idealHeight: 580)
    }

    // MARK: - 1. General & Appearance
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
                Toggle("啟動 App 時自動顯示桌面電池精靈", isOn: $model.autoShowBuddyOnLaunch)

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

        GroupBox("桌面電池精靈（懸浮管家）") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("外觀造型主題", selection: $model.buddySkin) {
                    ForEach(BuddySkin.allCases) { skin in
                        Text(skin.displayName).tag(skin)
                    }
                }
                .pickerStyle(.menu)

                Toggle("靠近螢幕邊緣時自動磁吸探頭（微縮半臉不擋視野）", isOn: $model.edgeDockingEnabled)
                Toggle("鎖定精靈位置（防止滑鼠拖曳誤觸）", isOn: $model.buddyLocked)

                HStack {
                    Text("位置管理：")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("重設精靈位置至螢幕右下角") {
                        BatteryLoggerAppDelegate.resetBuddyPosition()
                    }
                    .controlSize(.small)
                }

                Text("• 雙擊精靈：360 度特技翻轉，隨機揭開電芯壓差、累計陪伴時間或彩蛋！\n• 甩動物理：拖曳快速甩動時精靈會短暫暈眩（😵‍💫）。\n• 智慧情境：自動辨識快充瓦數、放電暴增警報、90分鐘久坐喝水提醒（☕️）與深夜節律（💤）。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }

        GroupBox("軟體版本與 GitHub 更新") {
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
                            Text("開源專案：github.com/mic1491/Battery-Logger-macOS")
                                .font(.caption2)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    Spacer()
                    if UpdateChecker.shared.isChecking {
                        ProgressView().controlSize(.small)
                    } else if UpdateChecker.shared.hasUpdate, let url = UpdateChecker.shared.releaseURL {
                        Button("下載新版") {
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

    // MARK: - 2. Notifications & iMessage
    @ViewBuilder
    var notificationsTab: some View {
        GroupBox("系統通知與警報") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("啟用系統原生通知橫幅", isOn: $model.notificationsEnabled)
                    .onChange(of: model.notificationsEnabled) { enabled in
                        if enabled { BatteryNotificationManager.shared.requestAuthorization() }
                    }
                if model.notificationsEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("達到保護上限時通知（如 85% / 90%）", isOn: $model.notifyOnLimitReached)
                        Toggle("電池高溫警報（溫度 ≥ 37°C 預防鼓包）", isOn: $model.notifyOnHighTemp)
                        Toggle("低電量預警（電量 ≤ 20% 避免過度放電）", isOn: $model.notifyOnLowBattery)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        GroupBox("📱 iPhone iMessage 充電完成通知") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("充電達標時自動發送 iMessage 至 iPhone", isOn: $model.notifyIPhoneViaIMessage)
                    .font(.subheadline.bold())

                if model.notifyIPhoneViaIMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("接收對象（您的 iPhone 手機號碼或 Apple ID 信箱）：")
                                .font(.caption.bold())
                            HStack {
                                TextField("例如：0912345678 或 mic1491@gmail.com", text: $model.iPhoneIMessageTarget)
                                    .textFieldStyle(.roundedBorder)

                                Button(action: {
                                    model.sendTestIMessage()
                                }) {
                                    HStack(spacing: 4) {
                                        if model.isTestingIMessage {
                                            ProgressView().controlSize(.small)
                                        } else {
                                            Image(systemName: "paperplane.fill")
                                        }
                                        Text("發送測試")
                                    }
                                }
                                .disabled(model.iPhoneIMessageTarget.trimmingCharacters(in: .whitespaces).isEmpty || model.isTestingIMessage)
                            }
                        }

                        if let testResult = model.iMessageTestResult {
                            HStack(spacing: 5) {
                                Image(systemName: testResult.isSuccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundStyle(testResult.isSuccess ? Color.green : Color.red)
                                Text(testResult.message)
                                    .font(.caption)
                                    .foregroundStyle(testResult.isSuccess ? Color.green : Color.red)
                            }
                        }

                        Picker("通知觸發時機", selection: $model.iPhoneNotifyThreshold) {
                            ForEach(IPhoneNotifyThreshold.allCases) { threshold in
                                Text(threshold.displayName).tag(threshold)
                            }
                        }
                        .pickerStyle(.radioGroup)

                        Text("• 零額外安裝：由 Mac 內建 Messages 服務直接送出，iPhone 與 Apple Watch 會同步即時收到 iMessage 通知與震動。\n• 每次接上電源只在首次達標時通知一次，拔掉電源後自動重置。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        GroupBox("🔌 智慧插座連動 (HomeKit / HTTP Webhook)") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("充電達上限時自動觸發智慧插座斷電", isOn: $model.smartPlugWebhookEnabled)
                    .font(.subheadline.bold())

                if model.smartPlugWebhookEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("達標斷電 Webhook URL：").font(.caption.bold())
                            HStack {
                                TextField("例如：http://192.168.1.50/relay/0?turn=off", text: $model.smartPlugTurnOffUrl)
                                    .textFieldStyle(.roundedBorder)
                                Button("測試斷電") {
                                    model.triggerSmartPlug(turnOff: true)
                                }
                                .controlSize(.small)
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text("低電量復電 Webhook URL：").font(.caption.bold())
                            HStack {
                                TextField("例如：http://192.168.1.50/relay/0?turn=on", text: $model.smartPlugTurnOnUrl)
                                    .textFieldStyle(.roundedBorder)
                                Button("測試復電") {
                                    model.triggerSmartPlug(turnOff: false)
                                }
                                .controlSize(.small)
                            }
                        }

                        Text("• 支援 Home Assistant, Tapo, Shelly, Eve, IFTTT 等支援 HTTP GET/POST 的區域網路或雲端智慧插座。\n• 達標時實體斷電，徹底免除充電頭長期插在牆壁待機之微量發熱。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }
    }
}
