import SwiftUI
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

// MARK: - 動態基準線與異常偵測引擎 (EWMA Anomaly Detector)

@MainActor
final class PowerAnomalyDetector: ObservableObject {
    static let shared = PowerAnomalyDetector()

    @Published var dynamicBaselineWatts: Double = 6.8 // 平滑基準瓦數（EWMA）
    @Published var currentDischargeWatts: Double = 0.0
    @Published var isAnomalySurgeActive: Bool = false
    @Published var surgeWattsDelta: Double = 0.0
    @Published var activeCulprits: [CulpritImpact] = []
    @Published var lastDetectionSummary: String = "目前放電平穩，無異常耗電進程"
    @Published var surgeCount: Int = 0 // 本次執行期間偵測到的突波次數

    private let alpha: Double = 0.15 // EWMA 衰減係數
    private let anomalyThresholdRatio: Double = 1.75 // 超出基準線 75% 觸發突波
    private let minimumSurgeDeltaWatts: Double = 4.5 // 最少突增 4.5W 才判定為異常

    private init() {}

    /// 傳入即時放電瓦數與電池殘量 Wh，進行動態基準線評估
    func evaluate(dischargeWatts: Double?, remainingWh: Double?, batteryPercent: Int?) {
        guard let currentW = dischargeWatts, currentW > 0.5 else {
            currentDischargeWatts = 0.0
            isAnomalySurgeActive = false
            activeCulprits.removeAll()
            lastDetectionSummary = "目前外接電源供電中，電池無放電負載"
            return
        }

        currentDischargeWatts = currentW

        // 判定突波 (Surge)
        let delta = currentW - dynamicBaselineWatts
        let ratio = currentW / max(dynamicBaselineWatts, 1.0)

        if delta >= minimumSurgeDeltaWatts && ratio >= anomalyThresholdRatio {
            if !isAnomalySurgeActive { surgeCount += 1 }
            isAnomalySurgeActive = true
            surgeWattsDelta = delta
            analyzeCulprits(deltaWatts: delta, remainingWh: remainingWh ?? 50.0, currentW: currentW)
            lastDetectionSummary = "⚠️ 偵測到異常放電突波 (+ \(String(format: "%.1f", delta))W)，已自動鎖定偷電進程！"
        } else {
            isAnomalySurgeActive = false
            surgeWattsDelta = 0.0
            activeCulprits.removeAll()
            // 平緩更新 EWMA 基準線 (僅在非突波時更新，避免基準線被拉高)
            dynamicBaselineWatts = (alpha * currentW) + ((1.0 - alpha) * dynamicBaselineWatts)
            lastDetectionSummary = "系統放電正常（基準線：\(String(format: "%.1f", dynamicBaselineWatts))W）"
        }
    }

    private func analyzeCulprits(deltaWatts: Double, remainingWh: Double, currentW: Double) {
        let topApps = EnergyVampireDetective.scanTopEnergyVampires()
        let totalCpu = topApps.reduce(0.0) { $0 + $1.cpuPercent }
        guard totalCpu > 0 else { return }

        // 依據各 App 佔 CPU 的權重，將突增的瓦數與縮短的壽命分配給各進程
        activeCulprits = topApps.map { app in
            let share = app.cpuPercent / max(totalCpu, 1.0)
            let appExtraW = deltaWatts * share
            // 計算每小時多掉多少 % 電量 (假設 100% 電量約為 70Wh)
            let drainPerHourPct = (appExtraW / 70.0) * 100.0

            // 縮短續航時間計算：(無此進程的續航 - 目前續航)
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

    /// 確認後以正常方式結束進程（App 可提示存檔），不使用 kill -9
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
