import Foundation
import IOKit
import IOKit.ps
import Security

final class BatteryHelperService: NSObject, NSXPCListenerDelegate, BatteryHelperProtocol {
    private let stateQueue = DispatchQueue(label: "local.codex.batterylogger.helper.state")
    private var closedLoopTimer: DispatchSourceTimer?
    private var iopsRunLoopSource: CFRunLoopSource?
    private var sigtermSource: DispatchSourceSignal?
    private var sigintSource: DispatchSourceSignal?

    override init() {
        super.init()
        applyPersistedStateOnLaunch()
        startClosedLoopMonitor()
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
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any],
               let cur = desc[kIOPSCurrentCapacityKey as String] as? Int {
                return cur
            }
        }
        return nil
    }

    /// 在 stateQueue 中執行閉迴路充電控制（用於無 BCLM 之 Apple Silicon 機型）
    @discardableResult
    private func enforceClosedLoopOnStateQueue(explicitLimit: Int? = nil) -> (success: Bool, error: String?) {
        if explicitLimit == nil {
            var bclmVal: Int32 = 0
            if BatteryLoggerReadChargeLimit(&bclmVal) == 1 {
                return (true, nil)
            }
        }
        var st = loadState()
        let limit = explicitLimit ?? st.chargeLimit
        st.chargeLimit = limit

        // 若目標為 100%，解除充電抑制
        if limit >= 100 {
            let code = BatteryLoggerSetChargingInhibited(0)
            st.chargingInhibited = false
            st.updatedAt = Date()
            saveState(st)
            return code == 1
                ? (true, nil)
                : (false, "解除 SMC 充電抑制失敗 (錯誤碼 \(code))")
        }

        // 若正處於主動放電 (adapterDisabled == true)，優先維持主動放電
        if st.adapterDisabled == true {
            saveState(st)
            return (true, nil)
        }

        let currentPct = readCurrentBatteryPercent() ?? 0
        let currentlyInhibited = st.chargingInhibited ?? false
        let shouldInhibit: Bool
        if currentPct >= limit {
            shouldInhibit = true
        } else if currentPct <= limit - 3 {
            shouldInhibit = false
        } else {
            shouldInhibit = currentlyInhibited
        }

        let code = BatteryLoggerSetChargingInhibited(shouldInhibit ? 1 : 0)
        if code == 1 {
            st.chargingInhibited = shouldInhibit
            st.updatedAt = Date()
            saveState(st)
            return (true, nil)
        } else {
            saveState(st)
            return (false, "寫入 Apple Silicon SMC 充電控制暫存器失敗 (錯誤碼 \(code))")
        }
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
            if let inhibit = state.chargingInhibited {
                _ = BatteryLoggerSetChargingInhibited(inhibit ? 1 : 0)
            }
            if let tcp = state.tcpKeepAliveOnBattery {
                _ = runPMSet(arguments: ["-b", "tcpkeepalive", tcp ? "1" : "0"])
            }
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
            stateQueue.sync {
                var st = loadState()
                st.chargeLimit = percent
                if percent == 100 {
                    st.chargingInhibited = false
                    _ = BatteryLoggerSetChargingInhibited(0)
                }
                st.updatedAt = Date()
                saveState(st)
            }
            reply(true, nil)
        } else {
            // Apple Silicon (無 BCLM)：改由 CHTE / CH0B / CH0C 閉迴路控制
            let result = stateQueue.sync {
                enforceClosedLoopOnStateQueue(explicitLimit: percent)
            }
            reply(result.success, result.error)
        }
    }

    func setChargingInhibited(_ inhibit: Bool, reply: @escaping (Bool, String?) -> Void) {
        let code = BatteryLoggerSetChargingInhibited(inhibit ? 1 : 0)
        if code == 1 {
            stateQueue.sync {
                var st = loadState()
                st.chargingInhibited = inhibit
                st.updatedAt = Date()
                saveState(st)
            }
            reply(true, nil)
        } else {
            reply(false, "設定 SMC 禁止充電暫存器失敗 (錯誤碼 \(code))")
        }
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
