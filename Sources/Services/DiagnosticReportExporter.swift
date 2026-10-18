import AppKit
import Foundation
import UniformTypeIdentifiers

/// 電池健康度與硬體深度診斷報告匯出器
@MainActor
public enum DiagnosticReportExporter {
    public static func buildReportText(
        snapshot snap: BatterySnapshot,
        displayChargeLimit: Int,
        displayChargeLimitBadge: String?
    ) -> String {
        let dateStr = ISO8601DateFormatter().string(from: Date())
        return """
        ================================================================================
        Mac 電池健康度與硬體深度診斷報告 (Battery Diagnostic Report)
        產生時間：\(dateStr)
        開發者：Matt · Battery Logger \(AppVersion.tag)
        ================================================================================

        【一、 系統與硬體資訊】
        • 設備型號：\(snap.model)
        • 處理器架構：\(snap.processor)
        • 記憶體容量：\(snap.memory)
        • 作業系統：macOS \(snap.macOS) (Build \(snap.build))
        • 電池序號：\(snap.serialNumber)
        • 電池製造商：\(snap.manufacturer)
        • 電池控制器晶片：\(snap.controllerModel)

        【二、 電池健康與壽命指標】
        • 當前電量百分比：\(snap.percent.map { "\($0)%" } ?? "—")
        • 電池健康狀態：\(snap.condition)
        • 電池健康度 (SoH)：\(snap.healthPercent.map { String(format: "%.1f%%", $0) } ?? "—")
        • 當前滿充電容量：\(snap.fullCapacity.map { "\($0) mAh" } ?? "—")
        • 原廠出廠設計容量：\(snap.designCapacity.map { "\($0) mAh" } ?? "—")
        • 已完成循環次數：\(snap.cycles.map { "\($0) 次" } ?? "—")
        • 壽命週期階段：\(snap.cycleStageExplanation)
        • 更換維修建議：\(snap.replacementAdvice)

        【三、 電芯微觀均衡評估 (Cell Balance)】
        • 各電芯即時電壓：\(snap.cellVoltages.isEmpty ? "系統未公開" : snap.cellVoltages.map { "\($0) mV" }.joined(separator: " · "))
        • 電芯最大壓差：\(snap.cellImbalanceMv.map { "\($0) mV" } ?? "—")
        • 壓差健康評估：\(snap.cellBalanceText)

        【四、 電源與即時熱力狀態】
        • 外接電源狀態：\(snap.externalPower == true ? "已連接電源轉接器" : "電池放電運作中")
        • 充電狀態：\(snap.powerStatusText)
        • 即時工作電壓：\(snap.voltage.map { String(format: "%.3f V", Double($0) / 1000.0) } ?? "—")
        • 即時充放電流：\(snap.current.map { "\($0) mA" } ?? "—")
        • 即時運作功率：\(snap.charging == true ? (snap.chargeWatts.map { String(format: "+%.2f W (充電中)", $0) } ?? "—") : (snap.dischargeWatts.map { String(format: "-%.2f W (放電中)", $0) } ?? "—"))
        • 電池即時溫度：\(snap.temperature.map { String(format: "%.1f °C", $0) } ?? "—")
        • 當前充電上限設定：\(displayChargeLimit)% (\(displayChargeLimitBadge ?? "常駐保護"))

        【五、 智慧保養綜合分析】
        • 狀態標籤：\(snap.impactAnalysis.level.tagText)
        • 診斷概述：\(snap.impactAnalysis.title)
        • 化學原理解析：\(snap.impactAnalysis.description)
        • 原廠保養建議：\(snap.impactAnalysis.suggestion)
        ================================================================================
        """
    }

    public static func promptAndExport(
        snapshot: BatterySnapshot,
        displayChargeLimit: Int,
        displayChargeLimitBadge: String?
    ) {
        let report = buildReportText(
            snapshot: snapshot,
            displayChargeLimit: displayChargeLimit,
            displayChargeLimitBadge: displayChargeLimitBadge
        )
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Mac_Battery_Diagnostic_Report_\(ISO8601DateFormatter().string(from: Date()).prefix(10)).txt"
        panel.title = "儲存電池健康診斷報告"
        panel.message = "選取儲存位置以保存電池完整硬體診斷報告。"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? report.write(to: url, atomically: true, encoding: .utf8)
    }
}
