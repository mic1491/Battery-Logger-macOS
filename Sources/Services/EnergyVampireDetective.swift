import AppKit
import Darwin
import Foundation

/// 原生程序能耗與 CPU 獵殺偵探（以 Darwin proc_listallpids + proc_pid_rusage 取代 /bin/ps 子程序）
enum EnergyVampireDetective {
    private struct ProcUsageSample {
        let wallTimeNs: UInt64
        let cpuTimeNs: UInt64
        let energyNj: UInt64
    }

    private static let lock = NSLock()
    private static var isScanning = false
    private static var previousSamples: [pid_t: ProcUsageSample] = [:]
    private static var lastSampleWallNs: UInt64 = 0

    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t(numer: 1, denom: 1)
        mach_timebase_info(&info)
        return info
    }()

    private static func ticksToNanoseconds(_ ticks: UInt64) -> UInt64 {
        if timebase.numer == timebase.denom {
            return ticks
        }
        return (ticks &* UInt64(timebase.numer)) / UInt64(max(1, timebase.denom))
    }

    private static func collectAllProcessSamples() -> (wallNs: UInt64, map: [pid_t: ProcUsageSample]) {
        let nowNs = DispatchTime.now().uptimeNanoseconds
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return (nowNs, [:]) }

        var pids = [pid_t](repeating: 0, count: Int(estimatedCount) + 64)
        let byteSize = Int32(pids.count * MemoryLayout<pid_t>.stride)
        let actualBytes = proc_listallpids(&pids, byteSize)
        guard actualBytes > 0 else { return (nowNs, [:]) }
        let count = Int(actualBytes) / MemoryLayout<pid_t>.stride

        var result: [pid_t: ProcUsageSample] = [:]
        result.reserveCapacity(count)

        for i in 0..<count {
            let pid = pids[i]
            guard pid > 0 else { continue }
            #if arch(arm64)
            var usage = rusage_info_v6()
            let rc = withUnsafeMutablePointer(to: &usage) { ptr -> Int32 in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, rebound)
                }
            }
            guard rc == 0 else { continue }
            let cpuTicks = usage.ri_user_time &+ usage.ri_system_time
            let cpuNs = ticksToNanoseconds(cpuTicks)
            let energyNj = usage.ri_energy_nj
            #else
            var usage = rusage_info_v4()
            let rc = withUnsafeMutablePointer(to: &usage) { ptr -> Int32 in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
                }
            }
            guard rc == 0 else { continue }
            let cpuTicks = usage.ri_user_time &+ usage.ri_system_time
            let cpuNs = ticksToNanoseconds(cpuTicks)
            let energyNj: UInt64 = 0
            #endif
            result[pid] = ProcUsageSample(
                wallTimeNs: nowNs,
                cpuTimeNs: cpuNs,
                energyNj: energyNj
            )
        }
        return (nowNs, result)
    }

    private static func processExecutableName(pid: pid_t) -> String? {
        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let len = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
        if len > 0 {
            let path = String(cString: pathBuffer)
            return URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
        return nil
    }

    static func scanTopEnergyVampires() -> [EnergyVampireApp] {
        lock.lock()
        guard !isScanning else {
            lock.unlock()
            return []
        }
        isScanning = true
        let cachedPrev = previousSamples
        let cachedWall = lastSampleWallNs
        lock.unlock()

        defer {
            lock.lock()
            isScanning = false
            lock.unlock()
        }

        let baseline: [pid_t: ProcUsageSample]
        let baseWallNs: UInt64
        let currentInit = collectAllProcessSamples()

        // 若尚無歷史基準或距離上次採樣超過 30 秒，短暫間隔 220ms 取得即時差分
        if cachedPrev.isEmpty || currentInit.wallNs <= cachedWall || (currentInit.wallNs - cachedWall) > 30_000_000_000 {
            baseline = currentInit.map
            baseWallNs = currentInit.wallNs
            usleep(220_000)
        } else {
            baseline = cachedPrev
            baseWallNs = cachedWall
        }

        let current = collectAllProcessSamples()
        lock.lock()
        previousSamples = current.map
        lastSampleWallNs = current.wallNs
        lock.unlock()

        guard current.wallNs > baseWallNs else { return [] }
        let elapsedWallNs = Double(current.wallNs - baseWallNs)
        guard elapsedWallNs >= 50_000_000 else { return [] } // 至少 50ms

        let ignoredNames = ["WindowServer", "launchd", "kernel_task", "BatteryLogger", "BatteryLoggerHelper", "loginwindow", "logd", "sysmond"]
        var candidates: [(pid: pid_t, cpuPct: Double, energyW: Double?)] = []

        for (pid, curSample) in current.map {
            guard let prevSample = baseline[pid], curSample.cpuTimeNs >= prevSample.cpuTimeNs else { continue }
            let deltaCpuNs = Double(curSample.cpuTimeNs - prevSample.cpuTimeNs)
            let cpuPercent = (deltaCpuNs / elapsedWallNs) * 100.0
            guard cpuPercent >= 5.0 else { continue }

            var energyWatts: Double? = nil
            if curSample.energyNj > prevSample.energyNj {
                let deltaEnergyJ = Double(curSample.energyNj - prevSample.energyNj) / 1_000_000_000.0
                let elapsedSec = elapsedWallNs / 1_000_000_000.0
                if elapsedSec > 0 {
                    energyWatts = deltaEnergyJ / elapsedSec
                }
            }
            candidates.append((pid, cpuPercent, energyWatts))
        }

        candidates.sort { $0.cpuPct > $1.cpuPct }

        var apps: [EnergyVampireApp] = []
        for item in candidates {
            let pid = item.pid
            let runningApp = NSRunningApplication(processIdentifier: pid)
            guard let rawName = runningApp?.localizedName ?? processExecutableName(pid: pid), !rawName.isEmpty else {
                continue
            }
            if ignoredNames.contains(where: { rawName.localizedCaseInsensitiveContains($0) }) {
                continue
            }
            apps.append(
                EnergyVampireApp(
                    id: Int(pid),
                    name: rawName,
                    cpuPercent: item.cpuPct,
                    bundleId: runningApp?.bundleIdentifier,
                    energyImpactWatts: item.energyW
                )
            )
            if apps.count >= 3 { break }
        }
        return apps
    }
}
