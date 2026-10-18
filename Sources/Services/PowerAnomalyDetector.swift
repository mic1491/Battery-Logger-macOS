import SwiftUI
import AppKit
import Foundation

// MARK: - 異常耗電兇手資料模型

struct CulpritImpact: Identifiable {
    let id: Int // PID
    let name: String
    let cpuPercent: Double
    let extraWatts: Double
    let batteryDrainPerHourPercent: Double
    let lostBatteryLifeMinutes: Int
    let bundleId: String?
}

// MARK: - 動態基準線與異常偵測引擎 (委派 Core/Analytics/EWMAAnomalyDetector)

@MainActor
final class PowerAnomalyDetector: ObservableObject {
    static let shared = PowerAnomalyDetector()

    @Published var dynamicBaselineWatts: Double = 6.8
    @Published var currentDischargeWatts: Double = 0.0
    @Published var isAnomalySurgeActive: Bool = false
    @Published var surgeWattsDelta: Double = 0.0
    @Published var activeCulprits: [CulpritImpact] = []
    @Published var lastDetectionSummary: String = "目前放電平穩，無異常耗電進程"
    @Published var surgeCount: Int = 0

    private var engine = EWMAAnomalyDetector()

    private init() {}

    func evaluate(dischargeWatts: Double?, remainingWh: Double?, batteryPercent: Int?) {
        guard let currentW = dischargeWatts, currentW > 0.5 else {
            currentDischargeWatts = 0.0
            isAnomalySurgeActive = false
            activeCulprits.removeAll()
            lastDetectionSummary = "目前外接電源供電中，電池無放電負載"
            return
        }

        currentDischargeWatts = currentW
        let res = engine.evaluate(dischargeWatts: currentW)
        dynamicBaselineWatts = res.baselineWatts
        isAnomalySurgeActive = res.isSurge
        surgeWattsDelta = res.deltaWatts
        surgeCount = res.surgeCount

        if res.isSurge {
            analyzeCulprits(deltaWatts: res.deltaWatts, remainingWh: remainingWh ?? 50.0, currentW: currentW)
            lastDetectionSummary = "⚠️ 偵測到異常放電突波 (+ \(String(format: "%.1f", res.deltaWatts))W)，已自動鎖定偷電進程！"
        } else {
            activeCulprits.removeAll()
            lastDetectionSummary = "系統放電正常（基準線：\(String(format: "%.1f", dynamicBaselineWatts))W）"
        }
    }

    private func analyzeCulprits(deltaWatts: Double, remainingWh: Double, currentW: Double) {
        let topApps = EnergyVampireDetective.scanTopEnergyVampires()
        let totalCpu = topApps.reduce(0.0) { $0 + $1.cpuPercent }
        guard totalCpu > 0 else { return }

        activeCulprits = topApps.map { app in
            let share = app.cpuPercent / max(totalCpu, 1.0)
            let appExtraW = deltaWatts * share
            let drainPerHourPct = (appExtraW / 70.0) * 100.0
            let normalHours = remainingWh / max(dynamicBaselineWatts, 1.0)
            let burdenedHours = remainingWh / max(currentW, 1.0)
            let lostMinutes = Int(max(0.0, (normalHours - burdenedHours) * 60.0 * share))

            return CulpritImpact(
                id: app.id,
                name: app.name,
                cpuPercent: app.cpuPercent,
                extraWatts: appExtraW,
                batteryDrainPerHourPercent: drainPerHourPct,
                lostBatteryLifeMinutes: lostMinutes,
                bundleId: app.bundleId
            )
        }
    }

    func terminateCulprit(pid: Int) {
        let name = activeCulprits.first(where: { $0.id == pid })?.name ?? "PID \(pid)"
        let alert = NSAlert()
        alert.messageText = "要結束「\(name)」嗎？"
        alert.informativeText = "將以正常方式要求結束，未存檔的資料可能會遺失。"
        alert.addButton(withTitle: "結束")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        if let app = NSRunningApplication(processIdentifier: pid_t(pid)) {
            app.terminate()
        } else {
            kill(pid_t(pid), SIGTERM)
        }

        activeCulprits.removeAll { $0.id == pid }
        if activeCulprits.isEmpty {
            isAnomalySurgeActive = false
            lastDetectionSummary = "已要求結束異常耗電進程，放電回穩中"
        }
    }
}
