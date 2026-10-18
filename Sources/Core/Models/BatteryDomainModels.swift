import Foundation

public struct BatteryDailyHealthRecord: Codable, Identifiable, Sendable {
    public var id: String { date }
    public let date: String
    public let percent: Int
    public let health: Double
    public let fullCapacity: Int
    public let designCapacity: Int
    public let cycles: Int
    public let maxMvDiff: Int?
    public let temperature: Double?

    public init(
        date: String,
        percent: Int,
        health: Double,
        fullCapacity: Int,
        designCapacity: Int,
        cycles: Int,
        maxMvDiff: Int?,
        temperature: Double?
    ) {
        self.date = date
        self.percent = percent
        self.health = health
        self.fullCapacity = fullCapacity
        self.designCapacity = designCapacity
        self.cycles = cycles
        self.maxMvDiff = maxMvDiff
        self.temperature = temperature
    }
}

/// 異常放電突波期間偵測到的高耗能應用
public struct EnergyVampireApp: Identifiable, Sendable {
    public let id: Int // pid
    public let name: String
    public let cpuPercent: Double
    public let bundleId: String?
    public let energyImpactWatts: Double?

    public init(id: Int, name: String, cpuPercent: Double, bundleId: String?, energyImpactWatts: Double? = nil) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.bundleId = bundleId
        self.energyImpactWatts = energyImpactWatts
    }
}

/// 行事曆會議或差旅外出提前預警
public struct CalendarOutingAlert: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let startTime: Date
    public let timeDescription: String

    public init(id: String, title: String, startTime: Date, timeDescription: String) {
        self.id = id
        self.title = title
        self.startTime = startTime
        self.timeDescription = timeDescription
    }
}

/// 休眠期間電量維持與喚醒原因診斷報告
public struct SleepGuardianReport: Codable, Identifiable, Sendable {
    public var id: String { date }
    public let date: String
    public let durationHours: Double
    public let drainPercent: Int
    public let wakeTemperature: Double
    public let isSafe: Bool
    public let summary: String
    public var darkWakeSuspected: Bool = false
    public var darkWakeCount: Int = 0
    public var topWakeReason: String? = nil
    public var topWakeProcess: String? = nil

    public init(
        date: String,
        durationHours: Double,
        drainPercent: Int,
        wakeTemperature: Double,
        isSafe: Bool,
        summary: String,
        darkWakeSuspected: Bool = false,
        darkWakeCount: Int = 0,
        topWakeReason: String? = nil,
        topWakeProcess: String? = nil
    ) {
        self.date = date
        self.durationHours = durationHours
        self.drainPercent = drainPercent
        self.wakeTemperature = wakeTemperature
        self.isSafe = isSafe
        self.summary = summary
        self.darkWakeSuspected = darkWakeSuspected
        self.darkWakeCount = darkWakeCount
        self.topWakeReason = topWakeReason
        self.topWakeProcess = topWakeProcess
    }
}

public struct BatteryImpactAnalysis: Sendable {
    public enum Level: String, Sendable {
        case optimal
        case good
        case warning
        case danger

        public var icon: String {
            switch self {
            case .optimal: return "shield.lefthalf.filled"
            case .good: return "checkmark.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .danger: return "flame.fill"
            }
        }

        public var tagText: String {
            switch self {
            case .optimal: return "黃金保養"
            case .good: return "良好狀態"
            case .warning: return "需注意"
            case .danger: return "損害風險"
            }
        }
    }

    public var level: Level
    public var title: String
    public var description: String
    public var suggestion: String
    public var cellVoltageEstimate: String

    public init(level: Level, title: String, description: String, suggestion: String, cellVoltageEstimate: String) {
        self.level = level
        self.title = title
        self.description = description
        self.suggestion = suggestion
        self.cellVoltageEstimate = cellVoltageEstimate
    }
}

public struct SystemDetails: Sendable {
    public var model = "—"
    public var processor = "—"
    public var memory = "—"
    public var macOS = "—"
    public var build = "—"
    public var condition = "—"

    public init(
        model: String = "—",
        processor: String = "—",
        memory: String = "—",
        macOS: String = "—",
        build: String = "—",
        condition: String = "—"
    ) {
        self.model = model
        self.processor = processor
        self.memory = memory
        self.macOS = macOS
        self.build = build
        self.condition = condition
    }
}

public struct LogSummary: Sendable {
    public let path: String
    public let model: String
    public let macOS: String
    public let start: Date
    public let end: Date
    public let startPercent: Int?
    public let endPercent: Int?
    public let startCapacity: Int?
    public let endCapacity: Int?
    public let awakeWh: Double?
    public let sleepSeconds: TimeInterval

    public init(
        path: String,
        model: String,
        macOS: String,
        start: Date,
        end: Date,
        startPercent: Int?,
        endPercent: Int?,
        startCapacity: Int?,
        endCapacity: Int?,
        awakeWh: Double?,
        sleepSeconds: TimeInterval
    ) {
        self.path = path
        self.model = model
        self.macOS = macOS
        self.start = start
        self.end = end
        self.startPercent = startPercent
        self.endPercent = endPercent
        self.startCapacity = startCapacity
        self.endCapacity = endCapacity
        self.awakeWh = awakeWh
        self.sleepSeconds = sleepSeconds
    }
}

public struct BatteryCompatibility: Sendable {
    public let machineModel: String
    public let batteryModel: String
    public let capacity: String
    public let sourceTitle: String
    public let sourceURL: String

    public static let catalog: [String: BatteryCompatibility] = [
        "MacBookPro16,2": BatteryCompatibility(machineModel: "A2251 · 13 吋 2020，四個 Thunderbolt 埠", batteryModel: "A1964", capacity: "5086 mAh · 58 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-a1989-a2251-battery"),
        "MacBookPro16,3": BatteryCompatibility(machineModel: "A2289 · 13 吋 2020，兩個 Thunderbolt 埠", batteryModel: "A2171", capacity: "5100 mAh · 58.2 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-2019-battery"),
        "MacBookPro17,1": BatteryCompatibility(machineModel: "A2338 · 13 吋 M1 2020", batteryModel: "A2171", capacity: "5100 mAh · 58.2 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-2019-battery"),
        "Mac14,7": BatteryCompatibility(machineModel: "A2338 · 13 吋 M2 2022", batteryModel: "A2171", capacity: "5100 mAh · 58.2 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-2019-battery"),
        "MacBookPro16,1": BatteryCompatibility(machineModel: "A2141 · 16 吋 2019", batteryModel: "A2113", capacity: "8790 mAh · 98.8 Wh · 11.36 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-16-2019-battery"),
        "MacBookPro16,4": BatteryCompatibility(machineModel: "A2141 · 16 吋 2019", batteryModel: "A2113", capacity: "8790 mAh · 98.8 Wh · 11.36 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-16-2019-battery"),
        "MacBookPro15,2": BatteryCompatibility(machineModel: "A1989 · 13 吋 2018–2019，四個 Thunderbolt 埠", batteryModel: "A1964", capacity: "5086 mAh · 58 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-a1989-a2251-battery"),
        "MacBookPro15,4": BatteryCompatibility(machineModel: "A2159 · 13 吋 2019，兩個 Thunderbolt 埠", batteryModel: "A2171", capacity: "5100 mAh · 58.2 Wh · 11.41 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-pro-13-retina-mid-2019-battery"),
        "MacBookAir9,1": BatteryCompatibility(machineModel: "A2179 · 13 吋 Intel 2020", batteryModel: "A1965", capacity: "4379 mAh · 49.9 Wh · 11.4 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-air-13-late-2018-early-2020-battery"),
        "MacBookAir10,1": BatteryCompatibility(machineModel: "A2337 · 13 吋 M1 2020", batteryModel: "A2389", capacity: "4380 mAh · 49.9 Wh · 11.39 V", sourceTitle: "iFixit 相容機型與電池規格", sourceURL: "https://www.ifixit.com/products/macbook-air-13-a2337-late-2020-battery")
    ]
}
