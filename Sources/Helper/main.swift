import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import Security

final class BatteryHelperService: NSObject, NSXPCListenerDelegate, BatteryHelperProtocol {
    private let stateQueue = DispatchQueue(label: "local.codex.batterylogger.helper.state")
    private var closedLoopTimer: DispatchSourceTimer?
    private var iopsRunLoopSource: CFRunLoopSource?
    private var sigtermSource: DispatchSourceSignal?
    private var sigintSource: DispatchSourceSignal?
    private var sleepObserver: SystemSleepObserver?
    private var scheduledWakeDate: Date?

    override init() {
        super.init()
        applyPersistedStateOnLaunch()
        startClosedLoopMonitor()
        startSleepObserver()
        setupSignalHandlers()
    }

    // MARK: - NSXPCListenerDelegate (Caller Code Signing Verification)

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        // 驗證呼叫端簽章 Identifier 必須為 local.codex.batterylogger.v2
        // 註：正式 Developer ID 簽章後可加上 anchor apple generic and certificate leaf[subject.OU] = "<TEAM_ID>"
        let requirement = "identifier \"\(BatteryHelperConstants.appBundleIdentifier)\""
        newConnection.setCodeSigningRequirement(requirement)

        newConnection.exportedInterface = NSXPCInterface(with: BatteryHelperProtocol.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    // MARK: - Signal Handlers & Safe Hardware Recovery

    private func setupSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)

        let termSrc = DispatchSource.makeSignalSource(signal: SIGTERM, queue: stateQueue)
        termSrc.setEventHandler { [weak self] in
            self?.restoreDefaultChargingLocked()
            exit(0)
        }
        termSrc.resume()
        sigtermSource = termSrc

        let intSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: stateQueue)
        intSrc.setEventHandler { [weak self] in
            self?.restoreDefaultChargingLocked()
            exit(0)
        }
        intSrc.resume()
        sigintSource = intSrc
    }

    private func restoreDefaultChargingLocked() {
        _ = BatteryLoggerSetChargingInhibited(0)
        _ = BatteryLoggerSetAdapterDisabled(0)
    }

    // MARK: - Closed-Loop Charge Monitor (Apple Silicon & Fallback)

    private func startClosedLoopMonitor() {
        let timer = DispatchSource.makeTimerSource(queue: stateQueue)
        timer.schedule(deadline: .now() + 30, repeating: 60, leeway: .seconds(5))
        timer.setEventHandler { [weak self] in
            self?.enforceClosedLoopOnStateQueue()
        }
        timer.resume()
        closedLoopTimer = timer

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let loopSource = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let helper = Unmanaged<BatteryHelperService>.fromOpaque(ctx).takeUnretainedValue()
            helper.stateQueue.async {
                helper.enforceClosedLoopOnStateQueue()
            }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
            iopsRunLoopSource = loopSource
        }
    }

    private func readCurrentBatteryPercent() -> Int? {
        readPowerSource().percent
    }

    private func readPowerSource() -> (percent: Int?, onAC: Bool) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, false)
        }
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any],
               let cur = desc[kIOPSCurrentCapacityKey as String] as? Int {
                let onAC = (desc[kIOPSPowerSourceStateKey as String] as? String) == kIOPSACPowerValue
                return (cur, onAC)
            }
        }
        return (nil, false)
    }

    // MARK: - Sleep Overcharge Guard（軟體閉迴路在睡眠中不會執行）

    private func startSleepObserver() {
        sleepObserver = SystemSleepObserver(
            onWillSleep: { [weak self] in
                self?.stateQueue.sync { self?.prepareForSleepOnStateQueue() }
            },
            onDidWake: { [weak self] in
                self?.stateQueue.async {
                    self?.cancelScheduledWakeOnStateQueue()
                    self?.enforceClosedLoopOnStateQueue()
                }
            }
        )
    }

    /// 入睡前：暫停主動放電（需 App 監控），並在仍低於上限充電時排程喚醒檢查，避免睡眠中一路充到 100%
    private func prepareForSleepOnStateQueue() {
        cancelScheduledWakeOnStateQueue()
        var st = loadState()
        if st.adapterDisabled == true, BatteryLoggerSetAdapterDisabled(0) == 1 {
            st.adapterDisabled = false
            st.updatedAt = Date()
            saveState(st)
        }
        _ = enforceClosedLoopOnStateQueue()

        st = loadState()
        var bclmVal: Int32 = 0
        let power = readPowerSource()
        guard let delay = ChargeSafetyPolicy.sleepWakeCheckDelay(
            currentPercent: power.percent,
            chargeLimit: st.chargeLimit,
            onAC: power.onAC,
            chargingInhibited: st.chargingInhibited ?? false,
            closedLoopEnabled: BatteryLoggerReadChargeLimit(&bclmVal) != 1
        ) else { return }

        let wakeDate = Date().addingTimeInterval(delay)
        if IOPMSchedulePowerEvent(wakeDate as CFDate, BatteryHelperConstants.machServiceName as CFString, kIOPMAutoWake as CFString) == kIOReturnSuccess {
            scheduledWakeDate = wakeDate
        }
    }

    private func cancelScheduledWakeOnStateQueue() {
        guard let date = scheduledWakeDate else { return }
        _ = IOPMCancelScheduledPowerEvent(date as CFDate, BatteryHelperConstants.machServiceName as CFString, kIOPMAutoWake as CFString)
        scheduledWakeDate = nil
    }

    /// 在 stateQueue 中執行充電安全評估：
    /// - Apple Silicon（無 BCLM）：閉迴路限充，且不得覆蓋有效的暫停充電租約
    /// - 所有機型：暫停租約到期自動復充；主動放電降至上限 / 安全下限自動接回電源
    @discardableResult
    private func enforceClosedLoopOnStateQueue(explicitLimit: Int? = nil) -> (success: Bool, error: String?) {
        var st = loadState()
        var changed = false
        if let explicitLimit, st.chargeLimit != explicitLimit {
            st.chargeLimit = explicitLimit
            changed = true
        }

        var bclmVal: Int32 = 0
        let closedLoopEnabled = explicitLimit != nil || BatteryLoggerReadChargeLimit(&bclmVal) != 1

        let now = Date()
        let holdActive = ChargeSafetyPolicy.isHoldActive(expiresAt: st.inhibitHoldExpiresAt, now: now)
        if !holdActive && st.inhibitHoldExpiresAt != nil {
            st.inhibitHoldExpiresAt = nil
            changed = true
        }

        let currentlyInhibited = st.chargingInhibited ?? false
        let currentlyAdapterDisabled = st.adapterDisabled ?? false
        let decision = ChargeSafetyPolicy.evaluate(
            currentPercent: readCurrentBatteryPercent(),
            chargeLimit: st.chargeLimit,
            closedLoopEnabled: closedLoopEnabled,
            currentlyInhibited: currentlyInhibited,
            holdActive: holdActive,
            adapterDisabled: currentlyAdapterDisabled
        )

        var errors: [String] = []
        if decision.adapterDisabled != currentlyAdapterDisabled {
            let code = BatteryLoggerSetAdapterDisabled(decision.adapterDisabled ? 1 : 0)
            if code == 1 {
                st.adapterDisabled = decision.adapterDisabled
                changed = true
            } else {
                errors.append("解除 SMC 電源旁路失敗 (錯誤碼 \(code))")
            }
        }

        // 閉迴路模式每次重新寫入以防 SMC 於睡眠 / 重置後遺失狀態；BCLM 模式僅於變更時寫入
        if closedLoopEnabled || decision.inhibitCharging != currentlyInhibited {
            let code = BatteryLoggerSetChargingInhibited(decision.inhibitCharging ? 1 : 0)
            if code == 1 {
                if decision.inhibitCharging != currentlyInhibited || st.chargingInhibited == nil {
                    st.chargingInhibited = decision.inhibitCharging
                    changed = true
                }
            } else {
                errors.append("寫入 SMC 充電控制暫存器失敗 (錯誤碼 \(code))")
            }
        }

        if changed {
            st.updatedAt = now
            saveState(st)
        }
        return errors.isEmpty ? (true, nil) : (false, errors.joined(separator: "；"))
    }

    // MARK: - Persisted State Management (/Library/Application Support/BatteryLogger/helper-state.json)

    private func loadState() -> HelperPersistedState {
        let url = URL(fileURLWithPath: BatteryHelperConstants.stateFilePath)
        guard let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(HelperPersistedState.self, from: data) else {
            return HelperPersistedState()
        }
        return state
    }

    private func saveState(_ state: HelperPersistedState) {
        let dirURL = URL(fileURLWithPath: BatteryHelperConstants.stateDirectoryPath, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: dirURL,
            withIntermediateDirectories: true,
            attributes: [
                .posixPermissions: 0o755,
                .ownerAccountID: 0,
                .groupOwnerAccountID: 0
            ]
        )
        let fileURL = URL(fileURLWithPath: BatteryHelperConstants.stateFilePath)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([
            .posixPermissions: 0o644,
            .ownerAccountID: 0,
            .groupOwnerAccountID: 0
        ], ofItemAtPath: BatteryHelperConstants.stateFilePath)
    }

    private func applyPersistedStateOnLaunch() {
        stateQueue.sync {
            let state = loadState()
            if (50...100).contains(state.chargeLimit) {
                let bclmCode = BatteryLoggerWriteChargeLimit(Int32(state.chargeLimit))
                if bclmCode != 1 {
                    _ = enforceClosedLoopOnStateQueue(explicitLimit: state.chargeLimit)
                }
            }
            if let tcp = state.tcpKeepAliveOnBattery {
                _ = runPMSet(arguments: ["-b", "tcpkeepalive", tcp ? "1" : "0"])
            }
            // 依租約、上限與放電安全閥重新決定充電抑制（取代直接回寫上次狀態）
            _ = enforceClosedLoopOnStateQueue()
        }
    }

    private func runPMSet(arguments: [String]) -> (success: Bool, error: String?) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = arguments
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                return (true, nil)
            } else {
                let msg = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return (false, msg ?? "pmset exited with code \(proc.terminationStatus)")
            }
        } catch {
            return (false, error.localizedDescription)
        }
    }

    // MARK: - BatteryHelperProtocol Implementation

    func readChargeLimit(reply: @escaping (Int, String?) -> Void) {
        var val: Int32 = 0
        if BatteryLoggerReadChargeLimit(&val) == 1 && (50...100).contains(val) {
            reply(Int(val), nil)
        } else {
            let state = stateQueue.sync { loadState() }
            reply(state.chargeLimit, nil)
        }
    }

    func setChargeLimit(_ percent: Int, reply: @escaping (Bool, String?) -> Void) {
        guard (50...100).contains(percent) else {
            reply(false, "充電上限必須介於 50% 至 100% 之間")
            return
        }
        let code = BatteryLoggerWriteChargeLimit(Int32(percent))
        if code == 1 {
            let result = stateQueue.sync { () -> (success: Bool, error: String?) in
                var st = loadState()
                st.chargeLimit = percent
                st.updatedAt = Date()
                saveState(st)
                // BCLM 機型：充電抑制只受暫停租約控制，不因上限變更而解除有效租約
                return enforceClosedLoopOnStateQueue()
            }
            reply(result.success, result.error)
        } else {
            // Apple Silicon (無 BCLM)：改由 CHTE / CH0B / CH0C 閉迴路控制
            let result = stateQueue.sync {
                enforceClosedLoopOnStateQueue(explicitLimit: percent)
            }
            reply(result.success, result.error)
        }
    }

    /// 暫停充電鎖（租約制）：inhibit = true 建立 / 續約，false 解除後交由閉迴路重新評估
    func setChargingInhibited(_ inhibit: Bool, reply: @escaping (Bool, String?) -> Void) {
        let result = stateQueue.sync { () -> (success: Bool, error: String?) in
            var st = loadState()
            st.inhibitHoldExpiresAt = inhibit ? Date().addingTimeInterval(ChargeSafetyPolicy.defaultHoldLease) : nil
            st.updatedAt = Date()
            saveState(st)
            return enforceClosedLoopOnStateQueue()
        }
        reply(result.success, result.error)
    }

    func setAdapterDisabled(_ disabled: Bool, reply: @escaping (Bool, String?) -> Void) {
        let code = BatteryLoggerSetAdapterDisabled(disabled ? 1 : 0)
        if code == 1 {
            stateQueue.sync {
                var st = loadState()
                st.adapterDisabled = disabled
                st.updatedAt = Date()
                saveState(st)
            }
            reply(true, nil)
        } else {
            reply(false, "設定 SMC 電源旁路暫存器失敗 (錯誤碼 \(code))")
        }
    }

    func setTCPKeepAliveOnBattery(_ enabled: Bool, reply: @escaping (Bool, String?) -> Void) {
        let res = runPMSet(arguments: ["-b", "tcpkeepalive", enabled ? "1" : "0"])
        if res.success {
            stateQueue.sync {
                var st = loadState()
                st.tcpKeepAliveOnBattery = enabled
                st.updatedAt = Date()
                saveState(st)
            }
        }
        reply(res.success, res.error)
    }

    func setLowPowerMode(_ enabled: Bool, reply: @escaping (Bool, String?) -> Void) {
        let res = runPMSet(arguments: ["-a", "lowpowermode", enabled ? "1" : "0"])
        reply(res.success, res.error)
    }

    func helperVersion(reply: @escaping (String) -> Void) {
        reply(AppVersion.display)
    }
}

let service = BatteryHelperService()
let listener = NSXPCListener(machServiceName: BatteryHelperConstants.machServiceName)
listener.delegate = service
listener.resume()
RunLoop.current.run()
