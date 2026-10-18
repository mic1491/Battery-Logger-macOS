import Foundation
import Darwin
import IOKit

/// 原生系統與硬體資訊讀取器（以 sysctlbyname 與 IOKit 取代開啟 /usr/sbin/sysctl、/usr/bin/sw_vers 子程序）
public enum SystemInfoReader {
    private static let cacheLock = NSLock()
    private static var cachedDetails: SystemDetails?

    /// 透過 sysctlbyname 直接讀取核心字串，零 Process 開銷
    public static func sysctlString(_ name: String) -> String? {
        var size: Int = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        return String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 透過 sysctlbyname 直接讀取 UInt64 整數
    public static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else {
            return nil
        }
        return value
    }

    /// 檢測是否為 Apple Silicon (arm64) 架構
    public static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        var val: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.optional.arm64", &val, &size, nil, 0) == 0 && val == 1 {
            return true
        }
        return false
        #endif
    }

    /// 讀取並快取靜態硬體與系統資訊（整段生命週期僅需計算一次）
    public static func readSystemDetails(forceRefresh: Bool = false) -> SystemDetails {
        cacheLock.lock()
        if !forceRefresh, let cached = cachedDetails {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        var details = SystemDetails()
        details.model = sysctlString("hw.model") ?? "Mac"
        if let brand = sysctlString("machdep.cpu.brand_string"), !brand.isEmpty {
            details.processor = brand
        } else {
            details.processor = isAppleSilicon ? "Apple Silicon" : "Intel"
        }

        let memBytes = ProcessInfo.processInfo.physicalMemory
        details.memory = String(format: "%.0f GB", Double(memBytes) / 1_073_741_824.0)

        let osVer = ProcessInfo.processInfo.operatingSystemVersion
        details.macOS = "\(osVer.majorVersion).\(osVer.minorVersion).\(osVer.patchVersion)"
        details.build = sysctlString("kern.osversion") ?? "—"

        details.condition = readBatteryConditionFromIOKit() ?? "正常"

        cacheLock.lock()
        cachedDetails = details
        cacheLock.unlock()
        return details
    }

    /// 直接從 IOKit AppleSmartBattery 推導電池健康狀態，避免每次呼叫耗時 1~2 秒的 system_profiler
    public static func readBatteryConditionFromIOKit() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        if let pf = (dict["PermanentFailureStatus"] as? NSNumber)?.intValue, pf != 0 {
            return "建議維修"
        }
        if let maxCap = (dict["MaxCapacity"] as? NSNumber)?.doubleValue,
           let designCap = (dict["DesignCapacity"] as? NSNumber)?.doubleValue,
           designCap > 0 {
            let soh = (maxCap / designCap) * 100.0
            if soh < 80.0 {
                return "建議維修"
            }
        }
        return "正常"
    }
}
