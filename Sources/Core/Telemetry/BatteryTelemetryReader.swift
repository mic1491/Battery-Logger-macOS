import Foundation
import IOKit
import IOKit.ps

/// IOKit AppleSmartBattery 與 IOPS 電池遙測讀取器（純核心邏輯，零 UI 依賴）
public enum BatteryTelemetryReader {
    /// 由外部（如 App target 的 SMCBridge）注入的 SMC 讀取閉包
    nonisolated(unsafe) public static var cpuTemperatureProvider: (() -> Double?)?
    nonisolated(unsafe) public static var chargeLimitProvider: (() -> Int?)?

    public static func readSnapshot() -> BatterySnapshot {
        var result = BatterySnapshot()
        let seconds = Int(ProcessInfo.processInfo.systemUptime)
        result.uptime = "\(seconds / 86400) 天 \((seconds % 86400) / 3600) 小時 \((seconds % 3600) / 60) 分"

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        var batteryDict: [String: Any]?
        if service != IO_OBJECT_NULL {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any] {
                batteryDict = dict
            }
            IOObjectRelease(service)
        }

        func intVal(_ key: String) -> Int? {
            guard let batteryDict, let val = batteryDict[key] else { return nil }
            if let n = val as? NSNumber { return n.intValue }
            if let i = val as? Int { return i }
            return nil
        }

        func strVal(_ key: String) -> String? {
            guard let batteryDict, let val = batteryDict[key] else { return nil }
            if let s = val as? String { return s }
            return nil
        }

        func boolVal(_ key: String) -> Bool? {
            guard let batteryDict, let val = batteryDict[key] else { return nil }
            if let b = val as? Bool { return b }
            if let n = val as? NSNumber { return n.boolValue }
            if let s = val as? String { return s == "Yes" || s == "true" }
            return nil
        }

        result.capacity = intVal("CurrentCapacity")
        result.fullCapacity = intVal("MaxCapacity")
        result.designCapacity = intVal("DesignCapacity")
        result.voltage = intVal("Voltage")
        result.current = intVal("Amperage")
        result.cycles = intVal("CycleCount")
        result.cpuTemperature = cpuTemperatureProvider?()
        result.timeRemaining = intVal("TimeRemaining")
        result.maxError = intVal("MaxErr")
        if let raw = strVal("Manufacturer") {
            result.manufacturer = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        if let raw = strVal("DeviceName") {
            result.controllerModel = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        if let rawTemp = intVal("Temperature") {
            result.temperature = Double(rawTemp) / 100.0
        }
        result.externalPower = boolVal("ExternalConnected")
        result.charging = boolVal("IsCharging")
        result.fullyCharged = boolVal("FullyCharged")
        result.externalChargeCapable = boolVal("ExternalChargeCapable")
        if let raw = strVal("Serial") {
            result.serialNumber = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        result.permanentFailureStatus = intVal("PermanentFailureStatus")

        if let batteryData = batteryDict?["BatteryData"] as? [String: Any] {
            if let uisoc = batteryData["UISoc"] as? Int {
                result.percent = uisoc
            } else if let uisocNum = batteryData["UISoc"] as? NSNumber {
                result.percent = uisocNum.intValue
            }
            if let cellArray = batteryData["CellVoltage"] as? [Int] {
                result.cellVoltages = cellArray
            } else if let cellNums = batteryData["CellVoltage"] as? [NSNumber] {
                result.cellVoltages = cellNums.map { $0.intValue }
            }
            if let qmaxArray = batteryData["Qmax"] as? [Int] {
                result.qmax = qmaxArray
            } else if let qmaxNums = batteryData["Qmax"] as? [NSNumber] {
                result.qmax = qmaxNums.map { $0.intValue }
            }
        }

        if let adapterDetails = batteryDict?["AdapterDetails"] as? [String: Any] {
            if let w = adapterDetails["Watts"] as? Int { result.adapterWatts = w }
            else if let wn = adapterDetails["Watts"] as? NSNumber { result.adapterWatts = wn.intValue }
            if let v = adapterDetails["AdapterVoltage"] as? Int { result.adapterVoltageMv = v }
            else if let vn = adapterDetails["AdapterVoltage"] as? NSNumber { result.adapterVoltageMv = vn.intValue }
            if let c = adapterDetails["Current"] as? Int { result.adapterCurrentMa = c }
            else if let cn = adapterDetails["Current"] as? NSNumber { result.adapterCurrentMa = cn.intValue }
        }

        var iopsCharging: Bool?
        var iopsExternalPower: Bool?
        var iopsFullyCharged: Bool?
        var iopsPercent: Int?

        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for item in list {
                guard let desc = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any] else { continue }
                if let val = desc[kIOPSIsChargingKey] {
                    if let b = val as? Bool { iopsCharging = b }
                    else if let n = val as? NSNumber { iopsCharging = n.boolValue }
                }
                if let state = desc[kIOPSPowerSourceStateKey] as? String {
                    if state == kIOPSACPowerValue { iopsExternalPower = true }
                    else if state == kIOPSBatteryPowerValue { iopsExternalPower = false }
                }
                if let val = desc[kIOPSIsChargedKey] {
                    if let b = val as? Bool { iopsFullyCharged = b }
                    else if let n = val as? NSNumber { iopsFullyCharged = n.boolValue }
                }
                if let cap = desc[kIOPSCurrentCapacityKey] as? Int {
                    iopsPercent = cap
                }
            }
        }

        if result.percent == nil {
            if let iopsPercent {
                result.percent = iopsPercent
            } else if let cur = result.capacity, let maxCap = result.fullCapacity, maxCap > 0 {
                result.percent = Swift.min(100, Swift.max(0, Int(Double(cur) / Double(maxCap) * 100.0)))
            }
        }

        if let iopsExternalPower {
            result.externalPower = iopsExternalPower
        }

        let isHardwareCharging = iopsCharging == true || result.charging == true || ((result.current ?? 0) > 50)
        let isFullyChargedSignal = iopsFullyCharged == true || result.fullyCharged == true
        result.fullyCharged = isFullyChargedSignal && ((result.percent ?? 0) >= 95)

        if result.externalPower == true {
            if result.fullyCharged == true || (result.percent ?? 0) == 100 {
                result.charging = false
            } else if isHardwareCharging {
                result.charging = true
            } else {
                result.charging = false
            }
        } else {
            result.charging = false
        }

        result.chargeLimit = chargeLimitProvider?()
        result.updated = Date()
        return result
    }
}
