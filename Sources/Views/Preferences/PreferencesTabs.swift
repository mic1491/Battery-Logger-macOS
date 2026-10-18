import AppKit
import SwiftUI

extension PreferencesSheet {
    // MARK: - 3. Intelligence & Core Protections
    @ViewBuilder
    var intelligenceTab: some View {
        // 🤖 智能管家與自動化守護系統
        GroupBox("🤖 智能管家與自動化守護系統") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("偷電怪獸偵探（背景異常高耗能程式即時通報與一鍵終止）", isOn: $model.rogueVampireDetectionEnabled)
                    .font(.subheadline.bold())
                if model.rogueVampireDetectionEnabled {
                    Text("• 當未插電且放電功率飆高時，自動揪出後台飆高 CPU 的惡意或未關閉程式，保護離線續航。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        // ⏰ 定時出門滿電衝刺預約
        GroupBox("⏰ 定時出門滿電衝刺預約 (Departure Schedule)") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("每日出門前自動 100% 滿電衝刺", isOn: $model.departureScheduleEnabled)
                    .font(.subheadline.bold())

                if model.departureScheduleEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("預定出發時間（24小時制，如 08:30）：")
                                .font(.caption.bold())
                            TextField("08:30", text: $model.departureTimeString)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                        }

                        Text("• 智慧避開夜間高壓：整夜插電時維持 85% 低應力保養，在出發前 60 分鐘自動啟動滿電衝刺，讓您出門時恰好 100% 滿電。\n• 出門拔掉電源線後，自動回歸 85% 保養上限。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        // 🌙 極致深度睡眠保護 (防止休眠掉電 10%)
        GroupBox("🌙 極致深度睡眠保護 (Extreme Deep Sleep)") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("闔蓋阻斷背景連網喚醒 (防休眠掉電 10%)")
                            .font(.subheadline.bold())
                        Text("關閉純電池下的休眠網路輪詢 (tcpkeepalive)。一整晚休眠掉電從 10% 降至 1~2%，開蓋喚醒立刻恢復連線。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action: {
                        model.toggleDeepSleepMode()
                    }) {
                        Text(model.isDeepSleepModeActive ? "已開啟 (極致深睡)" : "已停用 (預設喚醒)")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.isDeepSleepModeActive ? .green : .secondary)
                }
            }
            .padding(4)
        }

        // 🛡️ 開機登入前 SMC 守護 & 免密碼 XPC 特權服務 (SMAppService)
        GroupBox("🛡️ 開機登入前 SMC 守護與免密碼 XPC 服務 (SMAppService)") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple 原生 SMAppService + NSXPCConnection 安全特權服務")
                            .font(.subheadline.bold())
                        Text(model.isLaunchDaemonInstalled ? "✅ 已啟用：重開機停留在 FileVault 登入畫面時自動維持 \(model.userTargetLimit)% 上限，且所有充電上限、航行滑行與極致深睡切換皆透過 XPC 靜默完成！" : "尚未啟用：啟用後將由 macOS 系統安全託管背景服務，免除重複輸入密碼。")
                            .font(.caption2)
                            .foregroundStyle(model.isLaunchDaemonInstalled ? Color.green : Color.secondary)
                    }
                    Spacer()
                    if model.isLaunchDaemonInstalled {
                        Button("解除服務") {
                            model.uninstallLaunchDaemonHelper()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button("一鍵啟用 XPC 守護") {
                            model.installLaunchDaemonHelper()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
            .padding(4)
        }

        // 🍃 macOS 低耗電模式自動化
        GroupBox("🍃 macOS 低耗電模式自動化 (Low Power Mode)") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("電量低於 20% 且拔電時，自動啟用 macOS「低耗電模式」", isOn: $model.autoLowPowerModeEnabled)
                    .font(.subheadline.bold())

                Text("• 外出電池電量告急時，自動限制晶片能耗與螢幕高刷，為您爭取約 1 小時外出續航。\n• 重新插上充電器時，自動退出低耗電模式並恢復最高效能。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 18)
                }
            .padding(4)
        }

        // ⚡️ Apple 捷徑 (Shortcuts) 與 Siri URL Scheme
        GroupBox("⚡️ Apple 捷徑 (Shortcuts) 與 Siri URL Scheme") {
            VStack(alignment: .leading, spacing: 8) {
                Text("支援由 Apple「捷徑」App 或終端機直接透過 URL Scheme 指令控制 Mac 電池：")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 4) {
                    Text("• 解鎖 100% 衝刺：`open \"batterylogger://boost\"`")
                    Text("• 設定 80% 上限：`open \"batterylogger://limit?value=80\"`")
                    Text("• 切換主動放電：`open \"batterylogger://discharge\"`")
                    Text("• 切換航行保護：`open \"batterylogger://sailing\"`")
                }
                .font(.system(size: 11, design: .monospaced))
                .padding(6)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))

                Button("複製 Siri 捷徑 Open URL 範例") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("batterylogger://boost", forType: .string)
                }
                .controlSize(.small)
            }
            .padding(4)
        }
    }

    // MARK: - 4. Diagnostics & Science Knowledge
    @ViewBuilder
    var diagnosticsTab: some View {
        GroupBox("診斷與技術報表") {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("完整電池硬體診斷報告").font(.subheadline.bold())
                    Text("包含各電芯壓差、循環階段、SMC 狀態之純文字完整技術報告。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("匯出報告...") {
                    model.exportDiagnosticReport()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(4)
        }

        GroupBox("本機歷史紀錄與儲存空間管理") {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("自動資料輪替（保留最近 90 天 · 單一 CSV 上限 10 MB）").font(.subheadline.bold())
                    Text("統一儲存於 ~/Library/Application Support/BatteryLogger/。目前已記錄 \(model.healthHistory.count) 天的健康度樣本。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("清除本機歷史紀錄") {
                    model.stopRecording()
                    try? HealthHistoryStore.clearAllAppData()
                    model.healthHistory = []
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .controlSize(.small)
            }
            .padding(4)
        }

        GroupBox("鋰電池循環原理與科學保養指南") {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Q1: 怎麼充電會增加循環次數？")
                        .font(.caption.bold())
                        .foregroundStyle(.primary)
                    Text("• 循環次數是「累計 100% 總電量吞吐」才算一次，並非插拔次數！\n• 例如：從 30% 充到 80%（僅使用 50% 額度），需連續兩次才累計為 1 次循環。\n• 隨充隨用完全不會增加額外循環，請放心隨時充電！")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 3) {
                    Text("Q2: 為什麼建議一次充到 80%？（淺充保護）")
                        .font(.caption.bold())
                        .foregroundStyle(.primary)
                    Text("• 鋰離子電池最舒適的電壓區間為 30% ~ 80%（~3.85V ~ 4.05V）。\n• 當充超過 85% 時，電芯電壓會攀升至 4.2V~4.35V 極限高壓，容易加速電解液氧化並導致微膨脹。\n• 養成「30% 隨手充、80% 旁路斷電」的習慣，可讓電池有效使用年限延長 2 至 3 倍！")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 3) {
                    Text("Q3: 最傷電池的充電方式是什麼？")
                        .font(.caption.bold())
                        .foregroundStyle(.primary)
                    Text("• ① 深度過度放電（用到 0% 自動關機才充，負極銅箔易析出永久損壞）。\n• ② 高溫快充（邊充邊高負載或機身 >36°C，化學反應劇烈加劇衰減）。\n• ③ 長年 100% 插電滿載無限制（電芯長期待在 4.3V 極限高壓）。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(4)
        }
    }

    // MARK: - 5. Labs (Experimental & Companion Features)
    @ViewBuilder
    var labsTab: some View {
        GroupBox("🧪 實驗室說明與預設安全原則") {
            VStack(alignment: .leading, spacing: 4) {
                Text("此處收納伴侶型與進階擴充功能。為維持核心電量管理之純粹穩定與最小能耗，實驗室功能在新安裝時預設均為關閉，可依個人偏好選擇性啟用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }

        // 桌面電池精靈
        GroupBox("桌面電池精靈（懸浮伴侶）") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("啟動 App 時自動顯示桌面電池精靈", isOn: $model.autoShowBuddyOnLaunch)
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
            }
            .padding(4)
        }

        // 語音播報與行事曆
        GroupBox("語音播報與行事曆出門預測") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("語音播報系統（J.A.R.V.I.S. 嗓音 / 國語管家播報）", isOn: $model.voicePromptEnabled)
                Toggle("行事曆預測外出與滿電衝刺建議（智慧掃描今日行程）", isOn: $model.calendarOutingPredictionEnabled)
            }
            .padding(4)
        }

        // iPhone iMessage 充電完成通知
        GroupBox("📱 iPhone iMessage 充電完成推播") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("充電達標時自動發送 iMessage 至 iPhone", isOn: $model.notifyIPhoneViaIMessage)
                    .font(.subheadline.bold())

                if model.notifyIPhoneViaIMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("例如：0912345678 或 Apple ID 信箱", text: $model.iPhoneIMessageTarget)
                                .textFieldStyle(.roundedBorder)
                            Button("發送測試") {
                                model.sendTestIMessage()
                            }
                            .disabled(model.iPhoneIMessageTarget.trimmingCharacters(in: .whitespaces).isEmpty || model.isTestingIMessage)
                            .controlSize(.small)
                        }

                        if let testResult = model.iMessageTestResult {
                            Text(testResult.message)
                                .font(.caption)
                                .foregroundStyle(testResult.isSuccess ? Color.green : Color.red)
                        }

                        Picker("通知時機", selection: $model.iPhoneNotifyThreshold) {
                            ForEach(IPhoneNotifyThreshold.allCases) { threshold in
                                Text(threshold.displayName).tag(threshold)
                            }
                        }
                        .pickerStyle(.radioGroup)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        // 智慧插座連動
        GroupBox("🔌 智慧插座連動 (HomeKit / HTTP Webhook)") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("充電達上限時自動觸發智慧插座斷電", isOn: $model.smartPlugWebhookEnabled)
                    .font(.subheadline.bold())

                if model.smartPlugWebhookEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("達標斷電 Webhook URL (例如 http://192.168.1.50/relay/0?turn=off)", text: $model.smartPlugTurnOffUrl)
                            .textFieldStyle(.roundedBorder)
                        TextField("低電量復電 Webhook URL (例如 http://192.168.1.50/relay/0?turn=on)", text: $model.smartPlugTurnOnUrl)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.leading, 18)
                }
            }
            .padding(4)
        }

        // Google Gemini AI
        GroupBox("🧠 Google Gemini AI 智慧大腦問診") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SecureField("在此貼上您的 Gemini API Key", text: Binding(
                        get: { GeminiService.shared.apiKey },
                        set: { GeminiService.shared.apiKey = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)

                    if !GeminiService.shared.apiKey.isEmpty {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.green)
                    }
                }

                HStack(spacing: 12) {
                    Picker("模型選擇", selection: Binding(
                        get: { GeminiService.shared.selectedModel },
                        set: { GeminiService.shared.selectedModel = $0 }
                    )) {
                        ForEach(GeminiService.availableModels, id: \.id) { item in
                            Text(item.label).tag(item.id)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Toggle("AI 回應完成後自動語音朗讀（J.A.R.V.I.S. 嗓音）", isOn: Binding(
                    get: { GeminiService.shared.autoSpeakResponse },
                    set: { GeminiService.shared.autoSpeakResponse = $0 }
                ))
            }
            .padding(4)
        }
    }
}
