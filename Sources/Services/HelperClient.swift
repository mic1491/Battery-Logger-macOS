import Foundation
import ServiceManagement
import AppKit

/// SMAppService 特權守護程序與 XPC 通訊用戶端（取代舊版 SUID smc-battery-tool 與手動 LaunchDaemon）
@MainActor
public final class HelperClient: ObservableObject {
    public static let shared = HelperClient()

    private let daemonService = SMAppService.daemon(plistName: BatteryHelperConstants.daemonPlistName)
    private var xpcConnection: NSXPCConnection?

    @Published public private(set) var isDaemonEnabled: Bool = false
    @Published public private(set) var daemonNeedsApproval: Bool = false
    @Published public private(set) var statusDescription: String = ""

    public var isDaemonRegistered: Bool { isDaemonEnabled }

    nonisolated private static let legacySUIDToolPath = "/usr/local/bin/smc-battery-tool"
    nonisolated private static let legacyLaunchDaemonPlistPath = "/Library/LaunchDaemons/local.codex.batterylogger.helper.plist"

    private init() {
        refreshStatus()
    }

    public var hasLegacyArtifacts: Bool {
        FileManager.default.fileExists(atPath: Self.legacySUIDToolPath) ||
        FileManager.default.fileExists(atPath: Self.legacyLaunchDaemonPlistPath)
    }

    public func refreshStatus() {
        let st = daemonService.status
        isDaemonEnabled = (st == .enabled)
        daemonNeedsApproval = (st == .requiresApproval)
        switch st {
        case .enabled:
            statusDescription = "✅ SMAppService 特權守護已啟用（XPC 免密碼靜默控制）"
        case .requiresApproval:
            statusDescription = "⚠️ 需在「系統設定 > 一般 > 登入項目與延伸功能」中允許背景執行"
        case .notRegistered:
            statusDescription = "尚未註冊 SMAppService 特權守護"
        case .notFound:
            statusDescription = "找不到內建守護設定（請確認 App 位於 /Applications）"
        @unknown default:
            statusDescription = "未知狀態"
        }
    }

    private var hasRegisteredInSession = false

    /// 首次啟動新版時偵測舊版 SUID 工具或手動 LaunchDaemon，一次性清除並自動註冊 SMAppService
    public func migrateLegacyPrivilegedArtifactsIfNeeded() async {
        if hasLegacyArtifacts {
            let removed = await Task.detached(priority: .userInitiated) { () -> Bool in
                let cmd = "launchctl bootout system \(Self.legacyLaunchDaemonPlistPath) 2>/dev/null || launchctl unload \(Self.legacyLaunchDaemonPlistPath) 2>/dev/null || true; rm -f \(Self.legacyLaunchDaemonPlistPath) \(Self.legacySUIDToolPath)"
                let script = "do shell script \"\(cmd)\" with prompt \"Battery Logger 正在進行安全性升級：移除舊版 SUID 特權工具並遷移至 macOS 原生 SMAppService + XPC 安全架構：\" with administrator privileges"
                var err: NSDictionary?
                let res = NSAppleScript(source: script)?.executeAndReturnError(&err)
                return res != nil && err == nil
            }.value

            if removed {
                _ = installOrRegisterDaemon()
                BatteryNotificationManager.post(
                    title: "🛡️ 特權架構安全性升級完成",
                    body: "已移除舊版 SUID 工具並切換至 SMAppService + XPC 特權守護服務。",
                    category: .general
                )
            }
        } else {
            _ = installOrRegisterDaemon()
        }
        refreshStatus()
    }

    @discardableResult
    public func installOrRegisterDaemon(openSettingsIfNeeded: Bool = true) -> (success: Bool, error: String?) {
        do {
            try daemonService.register()
            hasRegisteredInSession = true
            refreshStatus()
            if daemonNeedsApproval {
                if openSettingsIfNeeded {
                    SMAppService.openSystemSettingsLoginItems()
                }
                return (false, "請在「系統設定 > 一般 > 登入項目與延伸功能」中允許 Battery Logger 在背景執行")
            }
            return (true, nil)
        } catch {
            refreshStatus()
            if daemonService.status == .enabled {
                hasRegisteredInSession = true
                return (true, nil)
            }
            if daemonNeedsApproval {
                if openSettingsIfNeeded {
                    SMAppService.openSystemSettingsLoginItems()
                }
                return (false, "請在「系統設定 > 一般 > 登入項目與延伸功能」中開啟 Battery Logger 背景權限")
            }
            return (false, error.localizedDescription)
        }
    }

    @discardableResult
    public func unregisterDaemon() -> (success: Bool, error: String?) {
        if let conn = xpcConnection,
           let proxy = conn.remoteObjectProxy as? BatteryHelperProtocol {
            proxy.setAdapterDisabled(false) { _, _ in }
            proxy.setChargingInhibited(false) { _, _ in }
            proxy.setChargeLimit(100) { _, _ in }
        }
        invalidateConnection()
        hasRegisteredInSession = false
        do {
            try daemonService.unregister()
            refreshStatus()
            return (true, nil)
        } catch {
            refreshStatus()
            return (false, error.localizedDescription)
        }
    }

    private func invalidateConnection() {
        xpcConnection?.invalidate()
        xpcConnection = nil
    }

    private func ensureConnection() -> NSXPCConnection {
        if !hasRegisteredInSession || daemonService.status == .notRegistered {
            try? daemonService.register()
            hasRegisteredInSession = true
            refreshStatus()
        }
        if let existing = xpcConnection {
            return existing
        }
        let conn = NSXPCConnection(machServiceName: BatteryHelperConstants.machServiceName, options: .privileged)
        conn.remoteObjectInterface = NSXPCInterface(with: BatteryHelperProtocol.self)
        conn.invalidationHandler = { [weak self] in
            Task { @MainActor in
                self?.xpcConnection = nil
            }
        }
        conn.interruptionHandler = { [weak self] in
            Task { @MainActor in
                self?.xpcConnection = nil
            }
        }
        conn.resume()
        xpcConnection = conn
        return conn
    }

    // MARK: - XPC Async Wrappers

    public func readChargeLimit() async -> (limit: Int, error: String?) {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (-1, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (-1, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.readChargeLimit { limit, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (limit, errStr))
            }
        }
    }

    public func setChargeLimit(_ percent: Int) async -> (success: Bool, error: String?) {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (false, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (false, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.setChargeLimit(percent) { ok, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (ok, errStr))
            }
        }
    }

    public func setChargingInhibited(_ inhibit: Bool) async -> (success: Bool, error: String?) {
        let conn = ensureConnection()
        let result: (success: Bool, error: String?) = await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (false, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (false, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.setChargingInhibited(inhibit) { ok, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (ok, errStr))
            }
        }
        if result.success {
            chargingHoldAssertedAt = inhibit ? Date() : nil
        }
        return result
    }

    private var chargingHoldAssertedAt: Date?

    /// 暫停充電鎖在 Helper 端為租約制，暫停期間定期續約；App 異常結束時租約到期即自動復充
    public func renewChargingHoldIfNeeded() async {
        guard let assertedAt = chargingHoldAssertedAt,
              Date().timeIntervalSince(assertedAt) >= ChargeSafetyPolicy.holdRenewInterval else { return }
        chargingHoldAssertedAt = Date()
        _ = await setChargingInhibited(true)
    }

    /// App 結束前同步解除主動放電，避免 Helper 持續停用電源轉接器（最多等待 1.5 秒）
    public func releaseDischargeBeforeTermination() {
        refreshStatus()
        guard isDaemonEnabled else { return }
        let conn = ensureConnection()
        let done = DispatchSemaphore(value: 0)
        let proxy = conn.remoteObjectProxyWithErrorHandler { _ in
            done.signal()
        } as? BatteryHelperProtocol
        guard let proxy else { return }
        proxy.setAdapterDisabled(false) { _, _ in
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1.5)
    }

    public func setAdapterDisabled(_ disabled: Bool) async -> (success: Bool, error: String?) {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (false, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (false, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.setAdapterDisabled(disabled) { ok, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (ok, errStr))
            }
        }
    }

    public func setForceDischargeOnAC(_ force: Bool) async -> (success: Bool, error: String?) {
        await setAdapterDisabled(force)
    }

    public func setTCPKeepAliveOnBattery(_ enabled: Bool) async -> (success: Bool, error: String?) {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (false, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (false, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.setTCPKeepAliveOnBattery(enabled) { ok, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (ok, errStr))
            }
        }
    }

    public func setLowPowerMode(_ enabled: Bool) async -> (success: Bool, error: String?) {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { err in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (false, err.localizedDescription))
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: (false, "無法建立 XPC 代理"))
                }
                return
            }

            proxy.setLowPowerMode(enabled) { ok, errStr in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (ok, errStr))
            }
        }
    }

    public func helperVersion() async -> String? {
        let conn = ensureConnection()
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let proxy = conn.remoteObjectProxyWithErrorHandler { _ in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: nil)
            } as? BatteryHelperProtocol

            guard let proxy else {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    continuation.resume(returning: nil)
                }
                return
            }

            proxy.helperVersion { ver in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: ver)
            }
        }
    }
}
