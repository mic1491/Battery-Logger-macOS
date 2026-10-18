import AppKit
import Foundation
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

extension BatteryModel {
    func checkLimitNotifications(snapshot: BatterySnapshot) {
        guard let pct = snapshot.percent else { return }
        let isChg = snapshot.charging == true
        let limit = userTargetLimit

        if isChg, limit <= 90, pct >= limit {
            if lastNotifiedPct != pct {
                lastNotifiedPct = pct
                Self.postNotification(
                    title: "已達 \(limit)% 充電上限",
                    body: "硬體已限制充入電池，可保持插電或依需求拔除電源線。"
                )
            }
        } else if pct < 20 && snapshot.externalPower == false {
            if lastNotifiedPct != pct {
                lastNotifiedPct = pct
                Self.postNotification(
                    title: "電量過低警告（\(pct)%）",
                    body: "進入深度過放區域，建議儘速連接充電器以保護電芯壽命。"
                )
            }
        } else if pct >= 25 && pct <= 80 {
            lastNotifiedPct = nil
        }
    }

    func sendTestIMessage() {
        let target = iPhoneIMessageTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        isTestingIMessage = true
        iMessageTestResult = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let testContent = "🔋【Mac 電池記錄器】iMessage 連線測試成功！\n當您的 Mac 充電達到目標電量時，將會自動發送即時推播通知至您的 iPhone。"
            let (success, err) = IMessageNotifier.send(target: target, content: testContent)
            DispatchQueue.main.async {
                self?.isTestingIMessage = false
                if success {
                    self?.iMessageTestResult = (true, "已成功發送測試 iMessage 至 \(target)！請查看 iPhone 訊息。")
                } else {
                    self?.iMessageTestResult = (false, "發送失敗：\(err ?? "請確認 Messages 已登入 iMessage 且號碼正確")")
                }
            }
        }
    }

    func checkIPhoneNotifications(snapshot: BatterySnapshot) {
        guard notifyIPhoneViaIMessage else { return }
        let target = iPhoneIMessageTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }

        let isAC = snapshot.externalPower == true
        if !isAC {
            notifiedIPhoneThresholds.removeAll()
            return
        }

        guard let pct = snapshot.percent else { return }
        let limit = userTargetLimit
        let tempStr = snapshot.temperature.map { String(format: "%.1f°C", $0) } ?? "正常"
        let healthStr = snapshot.healthPercent.map { String(format: "%.1f%%", $0) } ?? "良好"
        let cellDeltaStr = snapshot.cellImbalanceMv.map { "\($0) mV" } ?? "平衡"

        if (iPhoneNotifyThreshold == .atLimit || iPhoneNotifyThreshold == .both) && limit <= 95 {
            if pct >= limit && !notifiedIPhoneThresholds.contains(limit) {
                notifiedIPhoneThresholds.insert(limit)
                let msg = "🔋【Mac 電池提醒】已達 \(limit)% 充電上限！\n• 目前電量：\(pct)%\n• 電池溫度：\(tempStr)\n• 電芯壓差：\(cellDeltaStr)\n硬體已切換至保護狀態，可安心繼續插電或隨時拔除帶出門。"
                DispatchQueue.global(qos: .utility).async {
                    _ = IMessageNotifier.send(target: target, content: msg)
                }
            }
        }

        if iPhoneNotifyThreshold == .at100 || iPhoneNotifyThreshold == .both || (iPhoneNotifyThreshold == .atLimit && limit >= 100) {
            if pct >= 100 && !notifiedIPhoneThresholds.contains(100) {
                notifiedIPhoneThresholds.insert(100)
                let msg = "⚡️【Mac 電池提醒】電量已 100% 完全充飽！\n• 電池溫度：\(tempStr)\n• 健康度：\(healthStr)\n已充飽電，若不需出門建議適時拔掉充電線或開啟 85% 上限保護。"
                DispatchQueue.global(qos: .utility).async {
                    _ = IMessageNotifier.send(target: target, content: msg)
                }
            }
        }
    }

    // MARK: - Intelligent Subsystems Implementation

    func handleSleepStart() {
        isSystemSleeping = true
        refreshTimer?.invalidate()
        refreshTimer = nil
        sleepStartTime = Date()
        sleepStartPct = snapshot.percent
        sleepStartTemp = snapshot.temperature
        UserDefaults.standard.set(sleepStartTime?.timeIntervalSince1970, forKey: "last_sleep_timestamp")
        UserDefaults.standard.set(sleepStartPct, forKey: "last_sleep_percent")
        UserDefaults.standard.set(sleepStartTemp, forKey: "last_sleep_temp")
    }

    func handleSleepWake() {
        isSystemSleeping = false
        startFallbackRefreshTimerIfNeeded()
        let wakeTime = Date()
        let storedTs = UserDefaults.standard.double(forKey: "last_sleep_timestamp")
        let startTime = sleepStartTime ?? (storedTs > 0 ? Date(timeIntervalSince1970: storedTs) : nil)
        let startPct = sleepStartPct ?? UserDefaults.standard.integer(forKey: "last_sleep_percent")

        guard let start = startTime, startPct > 0 else { return }
        let currentPct = snapshot.percent ?? startPct
        let endTemp = snapshot.temperature ?? 25.0

        Task.detached(priority: .utility) {
            let logAnalysis = PMSetLogParser.parseRecentSystemLog()
            let report = SleepGuardian.buildReport(
                wakeTime: wakeTime,
                sleepStartTime: start,
                startPercent: startPct,
                endPercent: currentPct,
                wakeTemperature: endTemp,
                logAnalysis: logAnalysis
            )
            await MainActor.run {
                self.lastSleepReport = report
                if self.voicePromptEnabled {
                    let isIronMan = self.buddySkin == .arcReactor
                    let greet = isIronMan ?
                        "Good morning, Sir. Systems active. Sleep drain was \(report.drainPercent) percent." :
                        "長官您好，Mac 已喚醒。睡眠期間耗損 \(report.drainPercent)%，目前電量 \(currentPct)%。"
                    VoicePromptManager.shared.speak(text: greet, isJarvis: isIronMan)
                }
            }
        }

        sleepStartTime = nil
        sleepStartPct = nil
        sleepStartTemp = nil
        UserDefaults.standard.removeObject(forKey: "last_sleep_timestamp")
    }

    func analyzeRecentSleepLogManually() {
        let endTemp = snapshot.temperature ?? 25.0
        let currentPct = snapshot.percent ?? 80
        Task.detached(priority: .userInitiated) {
            guard let logAnalysis = PMSetLogParser.parseRecentSystemLog() else { return }
            let start = logAnalysis.sleepStart ?? Date().addingTimeInterval(-3600)
            let end = logAnalysis.wakeEnd ?? Date()
            let sPct = logAnalysis.startChargePercent ?? currentPct
            let ePct = logAnalysis.endChargePercent ?? currentPct
            let report = SleepGuardian.buildReport(
                wakeTime: end,
                sleepStartTime: start,
                startPercent: sPct,
                endPercent: ePct,
                wakeTemperature: endTemp,
                logAnalysis: logAnalysis
            )
            await MainActor.run {
                self.lastSleepReport = report
            }
        }
    }

    func checkCalendarOutings() {
        guard calendarOutingPredictionEnabled else {
            self.calendarOutingAlert = nil
            return
        }
        Task { @MainActor in
            if let alert = await CalendarOutingPredictor.shared.checkUpcomingOuting() {
                self.calendarOutingAlert = alert
                if self.voicePromptEnabled {
                    let eventKey = "announced_calendar_\(alert.id)"
                    if !UserDefaults.standard.bool(forKey: eventKey) {
                        UserDefaults.standard.set(true, forKey: eventKey)
                        let isIronMan = self.buddySkin == .arcReactor
                        let text = isIronMan ?
                            "Sir, calendar alert: You have '\(alert.title)' scheduled at \(alert.timeDescription). I recommend Boost Mode to charge to 100%." :
                            "提醒長官：行事曆偵測到「\(alert.title)」即將於 \(alert.timeDescription)。建議開啟衝刺模式充至 100% 以備外出！"
                        VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
                    }
                }
            } else {
                self.calendarOutingAlert = nil
            }
        }
    }

    func checkEnergyVampires(snapshot: BatterySnapshot) {
        guard !isSystemSleeping else { return }
        guard rogueVampireDetectionEnabled else {
            topEnergyVampires = []
            isRogueDrainAlert = false
            return
        }

        guard snapshot.externalPower == false else {
            if isRogueDrainAlert {
                isRogueDrainAlert = false
                topEnergyVampires = []
            }
            return
        }

        let now = Date()
        if let lastScan = lastVampireScanTime, now.timeIntervalSince(lastScan) < 8.0 {
            return
        }
        lastVampireScanTime = now

        let watts = snapshot.dischargeWatts ?? 0.0
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let vampires = EnergyVampireDetective.scanTopEnergyVampires()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.topEnergyVampires = vampires
                if let top = vampires.first, top.cpuPercent >= 25.0, watts >= 14.0 {
                    self.isRogueDrainAlert = true
                    self.rogueDrainWatts = watts

                    let lastVampireVoiceKey = "last_vampire_voice_pid"
                    let lastPid = UserDefaults.standard.integer(forKey: lastVampireVoiceKey)
                    if self.voicePromptEnabled && lastPid != top.id {
                        UserDefaults.standard.set(top.id, forKey: lastVampireVoiceKey)
                        let isIronMan = self.buddySkin == .arcReactor
                        let text = isIronMan ?
                            "Warning, Sir. Energy vampire detected: \(top.name) is drawing excessive power at \(String(format: "%.0f", top.cpuPercent)) percent CPU." :
                            "注意：偵測到「\(top.name)」正在劇烈耗電（佔用 \(String(format: "%.0f", top.cpuPercent))% CPU），放電功率達 \(String(format: "%.1f", watts)) 瓦！"
                        VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
                    }
                } else {
                    self.isRogueDrainAlert = false
                }
            }
        }
    }

    func terminateVampireApp(pid: Int) {
        if let running = NSRunningApplication(processIdentifier: pid_t(pid)) {
            running.terminate()
        } else {
            kill(pid_t(pid), SIGTERM)
        }
        topEnergyVampires.removeAll(where: { $0.id == pid })
        if topEnergyVampires.isEmpty || (topEnergyVampires.first?.cpuPercent ?? 0) < 25.0 {
            isRogueDrainAlert = false
        }
    }

    func triggerVoicePrompts(snapshot: BatterySnapshot) {
        guard voicePromptEnabled else { return }
        let isIronMan = buddySkin == .arcReactor

        if let isAC = snapshot.externalPower {
            if let lastAC = lastAnnouncedACState {
                if lastAC == false && isAC == true {
                    let text = isIronMan ? "Power grid connected. Arc Reactor charging online." : "電源已連接，正在為 Mac 充電與供電。"
                    VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
                } else if lastAC == true && isAC == false {
                    let text = isIronMan ? "Power disconnected. Running on internal Arc energy." : "電源已拔除，切換至電池供電模式。"
                    VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
                }
            }
            lastAnnouncedACState = isAC
        }

        if let pct = snapshot.percent {
            let limit = userTargetLimit
            if snapshot.externalPower == true && pct >= limit && limit <= 95 {
                if lastAnnouncedLimitReached != limit {
                    lastAnnouncedLimitReached = limit
                    let text = isIronMan ?
                        "Target charge capacity of \(limit) percent reached, Sir. Hardware bypass engaged." :
                        "報告長官，電量已達設定的 \(limit)% 上限，硬體已自動切換為旁路保護。"
                    VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
                }
            } else if pct < limit - 5 {
                lastAnnouncedLimitReached = nil
            }
        }

        if let pct = snapshot.percent, snapshot.externalPower == false {
            if pct <= 20 && !lastAnnouncedLowBattery {
                lastAnnouncedLowBattery = true
                let text = isIronMan ?
                    "Warning: Energy reserves down to \(pct) percent. Recommend docking immediately." :
                    "電量偏低警告：目前電量僅剩 \(pct)%，建議盡快連接充電器以保護電芯壽命。"
                VoicePromptManager.shared.speak(text: text, isJarvis: isIronMan)
            } else if pct >= 25 {
                lastAnnouncedLowBattery = false
            }
        }
    }

    // MARK: - Gemini AI Methods

    func askGemini(customPrompt: String? = nil) {
        let text = (customPrompt ?? geminiAiQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isGeminiQuerying = true
        geminiChatHistory.append((isUser: true, text: text))
        geminiAiQuery = ""

        let snap = self.snapshot
        let skin = self.buddySkin
        let vampires = self.topEnergyVampires
        let limit = self.displayChargeLimit

        Task { @MainActor in
            let response = await GeminiService.shared.generateResponse(
                prompt: text,
                snapshot: snap,
                skin: skin,
                topVampires: vampires,
                limit: limit
            )
            self.geminiAiResponse = response
            self.geminiChatHistory.append((isUser: false, text: response))
            self.isGeminiQuerying = false
        }
    }

    func requestGeminiDiagnosticReport() {
        askGemini(customPrompt: "請結合我這台 Mac 目前的型號、SOH健康度、循環次數、電芯壓差、即時放電瓦數與溫度，為我進行一次深度的電化學健康評估。列出：1. 當前健康評級 2. 潛在風險點 3. 客製化保養與充電上限建議 4. 二手轉售價值維護指南。請以清晰條列呈現。")
    }

    // MARK: - Diagnostic Report, CSV Session Logging, Comparison & Login Items

    func exportDiagnosticReport() {
        DiagnosticReportExporter.promptAndExport(
            snapshot: snapshot,
            displayChargeLimit: displayChargeLimit,
            displayChargeLimitBadge: displayChargeLimitBadge
        )
    }

    func startRecording() {
        guard !recording else { return }
        do {
            let file = try csvLogger.startNewSession()
            logPath = file.path
            recording = true
            sampleAndLog(event: "sample")
            timer = Timer.scheduledTimer(withTimeInterval: csvLogger.sampleInterval, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.sampleAndLog(event: "sample") }
            }
        } catch {
            errorMessage = "無法建立記錄檔：\(error.localizedDescription)"
        }
    }

    func stopRecording() {
        timer?.invalidate()
        timer = nil
        csvLogger.stop()
        recording = false
    }

    func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    func openLogFolder() {
        guard let folder = try? CSVSessionLogger.appSupportDirectory() else { return }
        NSWorkspace.shared.open(folder)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            syncLaunchAtLoginStatus()
            if launchAtLoginNeedsApproval {
                launchAtLoginMessage = "已加入登入項目，請在系統設定中允許 Battery Logger。"
            } else {
                launchAtLoginMessage = enabled ? "已設定登入時自動啟動。" : "已關閉登入時自動啟動。"
            }
        } catch {
            syncLaunchAtLoginStatus()
            launchAtLoginMessage = "設定失敗：\(error.localizedDescription)"
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func syncLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLoginEnabled = status == .enabled || status == .requiresApproval
        launchAtLoginNeedsApproval = status == .requiresApproval
    }

    func chooseComparisonFile(_ slot: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "選取 Battery Logger 匯出的 CSV 記錄"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if slot == 0 { comparisonFileA = url.path } else { comparisonFileB = url.path }
        if !comparisonFileA.isEmpty && !comparisonFileB.isEmpty { compareSessions() }
    }

    func compareSessions() {
        do {
            let a = try SessionComparator.summarizeCSV(at: URL(fileURLWithPath: comparisonFileA))
            let b = try SessionComparator.summarizeCSV(at: URL(fileURLWithPath: comparisonFileB))
            compareResult = SessionComparator.comparisonText(a, b)
        } catch {
            errorMessage = "讀取比較記錄失敗：\(error.localizedDescription)"
        }
    }

    func recordPowerEvent(_ event: String) {
        guard recording else { return }
        sampleAndLog(event: event)
    }

    func sampleAndLog(event: String) {
        var value = Self.readBatterySnapshot()
        if let details = systemDetails {
            value.model = details.model
            value.processor = details.processor
            value.memory = details.memory
            value.macOS = details.macOS
            value.build = details.build
            value.condition = details.condition
        }
        snapshot = value
        csvLogger.appendSample(snapshot: value, event: event)
    }
}

