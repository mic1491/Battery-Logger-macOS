import AppKit
import Foundation
import SwiftUI

extension BatteryModel {
    func applySmartGovernor(snapshot: BatterySnapshot) {
        guard smartAutoPilot else { return }
        let isAC = snapshot.externalPower == true
        let temp = snapshot.temperature ?? 25.0
        let currentLimit = userTargetLimit

        // 1. Unplug detection: If user enabled Boost Mode (100%) and unplugged, auto-reset to 85%
        if let lastAC = lastObservedOnAC {
            if lastAC == true && isAC == false && boostModeActive {
                boostModeActive = false
                smartStatusTip = "偵測到已拔除充電器出門，下次連接將自動恢復 85% 最佳保養。"
                Self.postNotification(
                    title: "已退出外出衝刺模式",
                    body: "偵測到電源線已拔除，下次充電將自動回到 85% 保養上限。"
                )
                setChargeLimit(85)
            }
        }
        lastObservedOnAC = isAC

        // 2. Thermal Safeguard (P2-3: Configurable threshold with automatic pause & 3°C hysteresis resume)
        let threshold = thermalProtectThresholdC
        let resumeTemp = threshold - 3.0
        if isAC && temp >= threshold && !thermalThrottleActive {
            let now = Date()
            if lastThermalThrottleTime == nil || now.timeIntervalSince(lastThermalThrottleTime!) > 300 {
                lastThermalThrottleTime = now
                thermalThrottleActive = true
                smartStatusTip = String(format: "🌡️ 高溫熱防護啟動（%.1f°C ≥ %.1f°C）：已自動暫停充電，待降溫至 %.1f°C 以下自動恢復。", temp, threshold, resumeTemp)
                Self.postNotification(
                    title: "🌡️ 高溫熱防護：自動暫停充電",
                    body: String(format: "電池溫度達 %.1f°C（門檻 %.1f°C），已暫停充電防止高溫高壓電解液產氣膨脹，降溫至 %.1f°C 將自動復充。", temp, threshold, resumeTemp)
                )
                Task { _ = await HelperClient.shared.setChargingInhibited(true) }
                if currentLimit > 80 {
                    writeSMCHardwareLimit(80)
                }
            }
        } else if temp <= resumeTemp && thermalThrottleActive {
            thermalThrottleActive = false
            smartStatusTip = String(format: "✅ 電池已降溫至 %.1f°C，自動恢復 %d%% 溫和充電。", temp, userTargetLimit)
            Task { _ = await HelperClient.shared.setChargingInhibited(false) }
            writeSMCHardwareLimit(userTargetLimit)
        } else if thermalThrottleActive {
            Task { await HelperClient.shared.renewChargingHoldIfNeeded() }
        }

        // 3. Sailing Mode
        if sailingModeEnabled && isAC && !boostModeActive && !isDischargeOnACActive {
            let target = userTargetLimit
            let lowerBound = max(60, target - sailingBuffer)
            if let pct = snapshot.percent {
                if pct >= target && !isSailingPaused {
                    isSailingPaused = true
                    smartStatusTip = "航行保護中：已達 \(target)% 上限，允許自然滑行至 \(lowerBound)% 以免微循環磨損。"
                    writeSMCHardwareLimit(lowerBound)
                    triggerSmartPlug(turnOff: true)
                } else if pct <= lowerBound && isSailingPaused {
                    isSailingPaused = false
                    smartStatusTip = "航行結束：電量已降至 \(lowerBound)%，恢復 \(target)% 溫和充電。"
                    writeSMCHardwareLimit(target)
                    triggerSmartPlug(turnOff: false)
                }
            }
        } else if !sailingModeEnabled && isSailingPaused {
            isSailingPaused = false
            writeSMCHardwareLimit(userTargetLimit)
        }

        // 4. Discharge on AC
        if isDischargeOnACActive && isAC {
            let target = userTargetLimit
            if let pct = snapshot.percent, pct <= target {
                isDischargeOnACActive = false
                smartStatusTip = "主動放電完成：電量已降至 \(target)% 上限，切回外接電源旁路保護！"
                Task { _ = await HelperClient.shared.setForceDischargeOnAC(false) }
                writeSMCHardwareLimit(target)
                Self.postNotification(title: "主動放電完成", body: "電量已降至 \(target)%，系統恢復外接電源旁路。")
            }
        }

        // 5. Dock Mode
        if dockModeEnabled && isAC && !boostModeActive && !isDischargeOnACActive && !isSailingPaused {
            let isMultiScreen = NSScreen.screens.count > 1
            if isMultiScreen && !isDockModeEngaged && userTargetLimit > 75 {
                isDockModeEngaged = true
                smartStatusTip = "桌面底座模式：偵測到外接顯示器，自動以 75% 甜蜜點供電防範高溫。"
                writeSMCHardwareLimit(75)
            } else if !isMultiScreen && isDockModeEngaged {
                isDockModeEngaged = false
                smartStatusTip = "已拔除外接顯示器，恢復 \(userTargetLimit)% 最佳保養。"
                writeSMCHardwareLimit(userTargetLimit)
            }
        }

        // 6. Scheduled Departure
        if departureScheduleEnabled && isAC && !boostModeActive {
            let comps = departureTimeString.split(separator: ":").compactMap { Int($0) }
            if comps.count == 2 {
                let depH = comps[0], depM = comps[1]
                let nowComps = Calendar.current.dateComponents([.hour, .minute], from: Date())
                if let nowH = nowComps.hour, let nowM = nowComps.minute {
                    let diff = (depH * 60 + depM) - (nowH * 60 + nowM)
                    if diff >= 0 && diff <= 60 {
                        activateBoostMode()
                        let isIronMan = buddySkin == .arcReactor
                        let prompt = isIronMan ?
                            "Sir, departure scheduled in \(diff) minutes. Engaging full boost charge to 100 percent." :
                            "長官，距離預約出門還有 \(diff) 分鐘，已自動啟動 100% 滿電衝刺！"
                        VoicePromptManager.shared.speak(text: prompt, isJarvis: isIronMan)
                        Self.postNotification(title: "🚀 出門預約衝刺啟動", body: "預定出門時間即將到達，已切換至 100% 滿充模式。")
                    }
                }
            }
        }

        // 7. Cell Swell Imbalance Warning
        if let diff = snapshot.cellImbalanceMv, diff >= 55 && !cellSwellWarningActive {
            cellSwellWarningActive = true
            Self.postNotification(
                title: "⚠️ 電芯壓差過大警報（\(diff) mV）",
                body: "偵測到多電芯嚴重不均衡，可能為局部微膨脹或電極老化前兆，建議檢查觸控板底蓋平整度。"
            )
        } else if let diff = snapshot.cellImbalanceMv, diff < 40 {
            cellSwellWarningActive = false
        }

        // 8. Auto Low Power Mode
        if autoLowPowerModeEnabled {
            if !isAC, let pct = snapshot.percent, pct <= 20 && !isLowPowerModeActive {
                isLowPowerModeActive = true
                setSystemLowPowerMode(enabled: true)
                smartStatusTip = "🍃 低耗電模式中：電量剩餘 \(pct)%，已自動限制 CPU/GPU 功耗以延長續航。"
                Self.postNotification(
                    title: "🍃 已自動啟用 macOS 低耗電模式",
                    body: "電量剩餘 \(pct)%，已主動降低背景能耗，為您多爭取約 1 小時外出續航。"
                )
            } else if isAC && isLowPowerModeActive {
                isLowPowerModeActive = false
                setSystemLowPowerMode(enabled: false)
                smartStatusTip = "⚡️ 已接上電源：自動退出低耗電模式，恢復全效能運算。"
                Self.postNotification(
                    title: "⚡️ 已退出低耗電模式",
                    body: "連接充電器，已自動恢復 Mac 最高峰值效能。"
                )
            }
        }

        // 9. Battery Health Degradation Milestone
        checkBatteryHealthDegradation(snapshot: snapshot)
    }

    func checkBatteryHealthDegradation(snapshot: BatterySnapshot) {
        guard let health = snapshot.healthPercent, health > 10 else { return }
        let lastSaved = UserDefaults.standard.double(forKey: "lastSavedHealthPercent")
        if lastSaved <= 0 {
            UserDefaults.standard.set(health, forKey: "lastSavedHealthPercent")
            return
        }

        if health < lastSaved && (lastSaved - health) >= 0.8 {
            UserDefaults.standard.set(health, forKey: "lastSavedHealthPercent")
            if health < 80.0 {
                Self.postNotification(
                    title: "🚨 電池最大容量跌破 80% 臨界值！",
                    body: "目前健康度為 \(String(format: "%.1f%%", health))。若仍在 AppleCare+ 或原廠 1 年保固期內，可至 Apple Store 直營店預約免費更換全新原廠電池！"
                )
            } else {
                Self.postNotification(
                    title: "📉 電池最大容量掉階提醒",
                    body: "電池最大容量由 \(String(format: "%.1f%%", lastSaved)) 變動為 \(String(format: "%.1f%%", health))。建議持續維持 85% 限制以延緩進一步氧化衰退。"
                )
            }
        }
    }

    func triggerSmartPlug(turnOff: Bool) {
        guard smartPlugWebhookEnabled else { return }
        SmartPlugWebhookService.trigger(urlString: turnOff ? smartPlugTurnOffUrl : smartPlugTurnOnUrl)
    }

    func toggleDischargeOnAC() {
        if isDischargeOnACActive {
            isDischargeOnACActive = false
            Task { _ = await HelperClient.shared.setForceDischargeOnAC(false) }
            writeSMCHardwareLimit(userTargetLimit)
            limitMessage = "已取消主動放電模式"
        } else {
            guard snapshot.externalPower == true, let pct = snapshot.percent, pct > userTargetLimit else {
                limitMessage = "目前電量未高於上限或未連接電源"
                return
            }
            isDischargeOnACActive = true
            smartStatusTip = "主動放電中：正在將電量降至 \(userTargetLimit)%…"
            Task { _ = await HelperClient.shared.setForceDischargeOnAC(true) }
            writeSMCHardwareLimit(userTargetLimit)
        }
    }

    func startCalibration() {
        isCalibrating = true
        calibrationStep = 1
        smartStatusTip = "【第 1 步】請拔掉充電線，正常使用至電量低於 15%（放電基準重置）。"
    }

    func advanceCalibrationStep() {
        if calibrationStep == 1 {
            calibrationStep = 2
            smartStatusTip = "【第 2 步】請連接充電器，開啟 100% 慢速充飽並持續插電 2 小時（校準電量計）。"
            activateBoostMode()
        } else if calibrationStep == 2 {
            calibrationStep = 0
            isCalibrating = false
            let now = Date()
            lastCalibrationDate = now
            SettingsStore.lastCalibrationDate = now
            smartStatusTip = "🎉 庫侖計校準流程已順利完成！晶片基準點已重置。"
            setChargeLimit(userTargetLimit)
        }
    }

    func checkCalibrationNotification() {
        guard isCalibrationDue && !isCalibrating else { return }
        let lastNotifiedTs = UserDefaults.standard.double(forKey: "lastCalibrationNotifiedTs")
        let now = Date().timeIntervalSince1970
        if now - lastNotifiedTs > 14 * 86400 {
            UserDefaults.standard.set(now, forKey: "lastCalibrationNotifiedTs")
            Self.postNotification(
                title: "⚖️ 庫侖計電量計校準建議",
                body: "\(calibrationDueMessage)。建議抽空開啟 App 進行引導校準以消除虛電誤差。"
            )
        }
    }

    func installLaunchDaemonHelper() {
        let targetVal = userTargetLimit
        let (success, err) = HelperClient.shared.installOrRegisterDaemon()
        if success {
            isLaunchDaemonInstalled = true
            isPrivilegedHelperInstalled = true
            Task { _ = await HelperClient.shared.setChargeLimit(targetVal) }
            Self.postNotification(title: "開機守護與 XPC 服務已啟用", body: "系統已註冊 SMAppService 守護服務，即使重開機停留在登入畫面亦會自動維持 \(targetVal)% 充電上限！")
        } else {
            errorMessage = err ?? "註冊 SMAppService 守護服務失敗"
        }
    }

    func uninstallLaunchDaemonHelper() {
        let (success, err) = HelperClient.shared.unregisterDaemon()
        if success {
            isLaunchDaemonInstalled = false
            isPrivilegedHelperInstalled = false
            Self.postNotification(title: "開機守護已解除", body: "已成功解除 SMAppService 底層守護服務。")
        } else if let err {
            errorMessage = err
        }
    }

    func installPrivilegedHelper() { installLaunchDaemonHelper() }
    func uninstallPrivilegedHelper() { uninstallLaunchDaemonHelper() }

    func setSystemLowPowerMode(enabled: Bool) {
        Task { _ = await HelperClient.shared.setLowPowerMode(enabled) }
    }

    func checkDeepSleepModeStatus() {
        Task.detached(priority: .utility) {
            let isOff = Self.readDeepSleepModeStatusSync()
            await MainActor.run { self.isDeepSleepModeActive = isOff }
        }
    }

    nonisolated static func readDeepSleepModeStatusSync() -> Bool {
        let pipe = Pipe()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["-g", "custom"]
        proc.standardOutput = pipe
        do { try proc.run() } catch { return false }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard let output = String(data: data, encoding: .utf8) else { return false }

        let batterySection = output.components(separatedBy: "AC Power:").first ?? ""
        guard let regex = try? NSRegularExpression(pattern: #"(?m)^\s*tcpkeepalive\s+(\d+)"#) else { return false }
        let nsRange = NSRange(batterySection.startIndex..<batterySection.endIndex, in: batterySection)
        guard let match = regex.firstMatch(in: batterySection, range: nsRange),
              let valRange = Range(match.range(at: 1), in: batterySection) else { return false }
        return batterySection[valRange] == "0"
    }

    func toggleDeepSleepMode() {
        let targetKeepAlive = isDeepSleepModeActive
        Task { @MainActor in
            let (ok, err) = await HelperClient.shared.setTCPKeepAliveOnBattery(targetKeepAlive)
            let actualIsDeepSleep = await Task.detached(priority: .userInitiated) {
                Self.readDeepSleepModeStatusSync()
            }.value
            self.isDeepSleepModeActive = actualIsDeepSleep
            if ok {
                let title = actualIsDeepSleep ? "🌙 已啟用極致深度睡眠" : "⚡️ 已恢復預設休眠連網"
                let msg = actualIsDeepSleep ?
                    "Mac 在電池模式下闔蓋休眠將不再被網路背景喚醒，整夜耗電降低至 1~2%！" :
                    "已恢復 Apple 預設休眠行為（允許休眠期間背景接收網路與尋找更新）。"
                Self.postNotification(title: title, body: msg)
            } else if let err {
                Self.postNotification(title: "休眠設定失敗", body: err)
            }
        }
    }

    func handleURL(_ url: URL) {
        guard url.scheme == "batterylogger" else { return }
        let host = url.host ?? url.path
        switch host {
        case "boost": activateBoostMode()
        case "limit":
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let valStr = comps.queryItems?.first(where: { $0.name == "value" })?.value,
               let val = Int(valStr), (50...100).contains(val) {
                setChargeLimit(val)
            }
        case "discharge": toggleDischargeOnAC()
        case "sailing": sailingModeEnabled.toggle()
        case "status": BatteryLoggerAppDelegate.showMainWindow()
        default: break
        }
    }

    func activateBoostMode() {
        boostModeActive = true
        smartStatusTip = "外出衝刺模式中：本次將充至 100%，出門拔掉充電線後會自動回歸 85% 保養。"
        setChargeLimit(100)
    }

    func setChargeLimit(_ newLimit: Int) {
        if newLimit >= 60 {
            userTargetLimit = newLimit
            SettingsStore.userTargetLimit = newLimit
            isSailingPaused = false
            isDischargeOnACActive = false
        }
        writeSMCHardwareLimit(newLimit)
    }

    func writeSMCHardwareLimit(_ newLimit: Int) {
        guard !isSettingLimit else { return }
        isSettingLimit = true
        limitMessage = "正在設定 \(newLimit)% 硬體上限…"

        Task { @MainActor in
            let (success, err) = await HelperClient.shared.setChargeLimit(newLimit)
            self.isSettingLimit = false
            if success {
                self.isLaunchDaemonInstalled = HelperClient.shared.isDaemonRegistered
                self.isPrivilegedHelperInstalled = HelperClient.shared.isDaemonRegistered
                self.refresh()
                let msg = newLimit == 100 ? "已解除限制，允許充至 100%（外出模式）" : "已成功設定硬體充電上限為 \(newLimit)%"
                self.limitMessage = msg
                Self.postNotification(title: "電池保養設定更新", body: msg)
            } else {
                self.limitMessage = "設定失敗：\(err ?? "未授權或硬體不支援")"
                self.errorMessage = err ?? "無法設定充電上限：請確認已於系統設定允許 Battery Logger 背景項目。"
            }
        }
    }
}
