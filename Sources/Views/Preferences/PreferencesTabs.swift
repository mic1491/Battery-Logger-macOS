import AppKit
import SwiftUI

extension PreferencesSheet {
    // MARK: - 3. Intelligence & AI
    @ViewBuilder
    var intelligenceTab: some View {
        // 🧠 Google Gemini AI 智慧大腦設定
        GroupBox("🧠 Google Gemini AI 智慧大腦設定") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Gemini API Key：")
                        .font(.caption.bold())
                    Spacer()
                    Button("免費取得 API Key (Google AI Studio)") {
                        NSWorkspace.shared.open(URL(string: "https://aistudio.google.com/app/apikey")!)
                    }
                    .controlSize(.small)
                }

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

                Text("• 零費用門檻：Google 提供個人開發者免費 API 呼叫額度（金鑰以 macOS Keychain 硬體級加密儲存）。\n• 智慧大腦連動：啟用後，桌面精靈泡泡可自由提問，主畫面亦能一鍵生成全方位電化學體檢報告。")
                    .font(.caption2)
                    .foregroundStyle(Color.secondary)
            }
            .padding(4)
        }

        // 🤖 智能管家與自動化守護系統
        GroupBox("🤖 智能管家與自動化守護系統") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("語音播報系統（J.A.R.V.I.S. 嗓音 / 國語管家播報）", isOn: $model.voicePromptEnabled)
                    .font(.subheadline.bold())
                if model.voicePromptEnabled {
                    Text("• 切換「鋼鐵人方舟反應爐」造型時，將以 J.A.R.V.I.S. 經典英國腔（en-GB）進行能量狀態語音播報。\n• 其他皮膚造型將以溫暖管家國語（zh-TW）即時提醒插拔電、達標旁路與低電量。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 18)
                }

                Toggle("偷電怪獸偵探（背景異常高耗能程式即時通報與一鍵終止）", isOn: $model.rogueVampireDetectionEnabled)
                    .font(.subheadline.bold())
                if model.rogueVampireDetectionEnabled {
                    Text("• 當未插電且放電功率飆高時，自動揪出後台飆高 CPU 的惡意或未關閉程式，保護離線續航。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 18)
                }

                Toggle("行事曆預測外出與滿電衝刺建議（智慧掃描今日行程）", isOn: $model.calendarOutingPredictionEnabled)
                    .font(.subheadline.bold())
                if model.calendarOutingPredictionEnabled {
                    Text("• 自動掃描行事曆會議與差旅外出，於出發前及早提醒開啟衝刺模式充至 100%。")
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
    }

    // MARK: - 4. Diagnostics & Science Knowledge
    @ViewBuilder
    var diagnosticsTab: some View {
        // 診斷報告導出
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

        // 本機歷史紀錄與資料輪替管理 (P1-4)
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

        // 鋰電池循環原理與科學保養指南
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
}
