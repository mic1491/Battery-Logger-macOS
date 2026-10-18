import AppKit
import Charts
import SwiftUI

extension DashboardView {
    // MARK: - Tab 2: 🧠 智能守護與 AI

    @ViewBuilder
    var intelligenceTab: some View {
        AdaptiveOptimizerCard(model: model)
        AppleCareRadarCard(model: model)
        SmartIntelligenceCard(model: model)
    }

    // MARK: - Tab 3: 🔬 深度技術與分析

    @ViewBuilder
    var diagnosticsTab: some View {
        cellSwellCard
        calibrationCard

        if !model.healthHistory.isEmpty {
            healthHistoryCard
        }

        loggingControlCard
        comparisonCard
        activityMonitorCard
    }

    @ViewBuilder
    var cellSwellCard: some View {
        GroupBox {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill((model.snapshot.cellSwellRisk?.level.color ?? .green).opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.title2)
                        .foregroundStyle(model.snapshot.cellSwellRisk?.level.color ?? .green)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("電芯微膨脹與壓差早期預警")
                            .font(.subheadline.bold())
                        if let swell = model.snapshot.cellSwellRisk {
                            Text(swell.level.title)
                                .font(.caption2.bold())
                                .foregroundStyle(swell.level.color)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(swell.level.color.opacity(0.12), in: Capsule())
                        }
                    }

                    if let swell = model.snapshot.cellSwellRisk {
                        Text(swell.tip)
                            .font(.caption2)
                            .foregroundStyle(Color.secondary)
                    }

                    HStack(spacing: 12) {
                        Text("電芯即時電壓：\(model.snapshot.cellVoltages.isEmpty ? "未公開" : model.snapshot.cellVoltages.map { "\($0) mV" }.joined(separator: " · "))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if let delta = model.snapshot.cellImbalanceMv {
                            Text("最大壓差：\(delta) mV")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(delta > 35 ? Color.orange : Color.green)
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer()
            }
            .padding(6)
        } label: {
            Label("電芯微觀健康度 · 物理鼓包防範", systemImage: "waveform.path.badge.plus")
                .font(.headline)
        }
    }

    @ViewBuilder
    var calibrationCard: some View {
        GroupBox {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: "gauge.with.needle")
                        .font(.title2)
                        .foregroundStyle(Color.orange)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("庫侖計電量計校準助理")
                            .font(.subheadline.bold())
                        Spacer()
                        if model.isCalibrating {
                            Text("校準進行中（步驟 \(model.calibrationStep)/2）")
                                .font(.caption2.bold())
                                .foregroundStyle(Color.purple)
                        } else if let days = model.daysSinceLastCalibration {
                            HStack(spacing: 4) {
                                Text("距上次校準已 \(days) 天")
                                Text(days >= 45 ? "（建議校準）" : "（精度良好）")
                                    .fontWeight(.bold)
                            }
                            .font(.caption2)
                            .foregroundStyle(days >= 45 ? Color.orange : Color.green)
                        } else {
                            Text("尚未校準過（建議執行初次基準校準）")
                                .font(.caption2.bold())
                                .foregroundStyle(Color.orange)
                        }
                    }

                    Text("長期將電量鎖在 80% 時，Mac 庫侖計可能累積微量容量估計誤差。校準引導透過單次完整放電（15%）與慢充（100%）重置晶片電化學基準線。")
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)

                    if model.isCalibrating {
                        HStack {
                            Text(model.calibrationStep == 1 ? "請正常使用並拔除電源，放電至 15% 以下…" : "請連接充電器慢充至 100%，並持續插電 2 小時…")
                                .font(.caption.bold())
                                .foregroundStyle(Color.purple)
                            Spacer()
                            Button(model.calibrationStep == 1 ? "已低於 15%（進入下一步）" : "已充飽 100%（完成校準）") {
                                model.advanceCalibrationStep()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.purple)
                            .controlSize(.small)
                        }
                        .padding(.top, 2)
                    } else {
                        HStack {
                            Button("開始引導校準流程") {
                                model.startCalibration()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Spacer()
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(6)
        } label: {
            Label("電量精度校準 · 消除虛電與跳電", systemImage: "arrow.triangle.2.circlepath.circle")
                .font(.headline)
        }
    }

    @ViewBuilder
    var healthHistoryCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("電池長期健康度與容量歷史記錄", systemImage: "chart.xyaxis.line")
                        .font(.headline)
                    Spacer()
                    Text("已累計記錄 \(model.healthHistory.count) 天樣本")
                        .font(.caption).foregroundStyle(Color.secondary)
                }

                if model.healthHistory.count >= 2 {
                    Chart(model.healthHistory.suffix(30)) { item in
                        AreaMark(
                            x: .value("日期", String(item.date.suffix(5))),
                            yStart: .value("基準", 75.0),
                            yEnd: .value("健康度", item.health)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.green.opacity(0.22), Color.green.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("日期", String(item.date.suffix(5))),
                            y: .value("健康度", item.health)
                        )
                        .foregroundStyle(Color.green)
                        .symbol(Circle())
                    }
                    .chartYScale(domain: 75...105)
                    .frame(height: 110)
                    .padding(.vertical, 2)
                }

                HStack(spacing: 24) {
                    if let first = model.healthHistory.first, let last = model.healthHistory.last {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("首日紀錄健康度").font(.caption).foregroundStyle(Color.secondary)
                            Text(String(format: "%.1f%% (%@)", first.health, first.date))
                                .font(.subheadline.bold())
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("當前健康度").font(.caption).foregroundStyle(Color.secondary)
                            Text(String(format: "%.1f%% (%@)", last.health, last.date))
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.green)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("循環累積歷程").font(.caption).foregroundStyle(Color.secondary)
                            Text("\(last.cycles) 次 (累積增加 +\(max(0, last.cycles - first.cycles)) 次)")
                                .font(.subheadline.bold())
                        }
                        Spacer()
                        Button("匯出完整診斷報告") {
                            model.exportDiagnosticReport()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            .padding(6)
        }
    }

    @ViewBuilder
    var loggingControlCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button(model.recording ? "停止記錄" : "開始記錄") {
                        model.recording ? model.stopRecording() : model.startRecording()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.recording ? Color.red : Color.accentColor)

                    if model.recording {
                        Text("CSV：\(model.logPath)").font(.caption).lineLimit(1).textSelection(.enabled)
                    }

                    Button("開啟記錄資料夾") { model.openLogFolder() }
                    Spacer()
                }

                Text("百分比採用電池控制器的 UISoc；電池端瓦數由電流 × 電壓即時計算，代表流入／流出電池之淨功率。")
                    .font(.caption2).foregroundStyle(Color.secondary)
            }
            .padding(4)
        } label: {
            Label("電池取樣與 CSV 記錄", systemImage: "waveform.path.ecg")
                .font(.headline)
        }
    }

    @ViewBuilder
    var comparisonCard: some View {
        GroupBox("比較兩次測試記錄") {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Button(model.comparisonFileA.isEmpty ? "選記錄 A…" : "更換記錄 A…") { model.chooseComparisonFile(0) }
                    Button(model.comparisonFileB.isEmpty ? "選記錄 B…" : "更換記錄 B…") { model.chooseComparisonFile(1) }
                    if !model.comparisonFileA.isEmpty && !model.comparisonFileB.isEmpty {
                        Button("重新比較") { model.compareSessions() }
                    }
                }
                if !model.comparisonFileA.isEmpty || !model.comparisonFileB.isEmpty {
                    Text("A：\(model.comparisonFileA.isEmpty ? "尚未選取" : URL(fileURLWithPath: model.comparisonFileA).lastPathComponent)　B：\(model.comparisonFileB.isEmpty ? "尚未選取" : URL(fileURLWithPath: model.comparisonFileB).lastPathComponent)")
                        .font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                }
                if let report = model.compareResult {
                    ScrollView {
                        Text(report).font(.callout).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 145)
                } else {
                    Text("選取兩個 CSV 記錄，自動比較系統版本、測試時長、電量與容量變化、清醒期間 Wh，以及記錄到的合蓋睡眠時間。")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    var activityMonitorCard: some View {
        GroupBox("其他 App 的耗電監控與分析") {
            VStack(alignment: .leading, spacing: 8) {
                Text("活動監視器的「能源」頁面會顯示程序的 Energy Impact 指標；powermetrics 也能在命令列列出各行程功耗。")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)

                HStack {
                    Button("打開活動監視器") { model.openActivityMonitor() }
                    Button("複製程序耗電指令") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("sudo powermetrics --samplers tasks --show-process-energy -i 10000 -n 6", forType: .string)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    func metric(_ title: String, _ value: String, icon: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let icon {
                Label(title, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value).font(.title3.monospacedDigit().bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)：\(value)")
    }
}
