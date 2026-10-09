import SwiftUI

struct AdaptiveOptimizerCard: View {
    @ObservedObject var model: BatteryModel
    @ObservedObject var optimizer = AdaptiveOptimizerService.shared
    @ObservedObject var anomalyDetector = PowerAnomalyDetector.shared
    @ObservedObject var electroChem = ElectrochemicalModelService.shared
    @ObservedObject var contextual = ContextualBatteryPredictor.shared
    @State private var showingWeeklyReport = false

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                // Header with Auto-Pilot toggle & Weekly Report button
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(optimizer.detectedWorkStyle.rawValue)
                                .font(.subheadline.bold())
                                .foregroundStyle(optimizer.detectedWorkStyle.color)
                            Text("• 信心度 \(Int(optimizer.confidenceScore * 100))%")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text("主動學習一週 24 小時充放電作息，自動切換 80% 旁路保護與出門預充")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        WeeklyBatteryReportService.shared.generateReport(snapshot: model.snapshot, history: model.healthHistory)
                        showingWeeklyReport = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chart.bar.doc.horizontal")
                            Text("每週 AI 健檢週報")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Toggle("自適應調度", isOn: $optimizer.isAutoAdaptiveEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                Divider()

                // 1. 當前自適應策略 Banner
                HStack(spacing: 12) {
                    Image(systemName: optimizer.currentStrategy == .preChargeDeparture ? "bolt.badge.clock.fill" : "shield.checkered")
                        .font(.title2)
                        .foregroundStyle(optimizer.currentStrategy == .preChargeDeparture ? .orange : .green)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(optimizer.currentStrategy.rawValue)
                            .font(.caption.bold())
                            .foregroundStyle(.primary)
                        Text(optimizer.currentStrategy.description)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))

                // 2. 雙核心指標：老化壓力指數 (0~100) 與 情境感知預計續航
                HStack(spacing: 12) {
                    // 電芯老化壓力指數
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("電芯老化壓力指數")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(electroChem.agingStressScore) 分")
                                .font(.caption.bold())
                                .foregroundStyle(electroChem.stressLevel.color)
                        }
                        ProgressView(value: Double(electroChem.agingStressScore), total: 100.0)
                            .tint(electroChem.stressLevel.color)
                            .controlSize(.small)
                        HStack {
                            Text(electroChem.stressLevel.rawValue)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(electroChem.stressLevel.color)
                            Spacer()
                            Text("平滑 SOH: \(String(format: "%.1f%%", electroChem.filteredSOHPercent))")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(electroChem.stressLevel.color.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                    // 情境感知續航預測
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("情境感知續航")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(contextual.detectedContext.rawValue)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.blue)
                        }
                        if model.snapshot.externalPower == false {
                            Text(contextual.confidenceRangeText)
                                .font(.caption.bold())
                                .foregroundStyle(.primary)
                            Text(contextual.contextualSummary)
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else {
                            Text("外接供電中（電量飽和保護）")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                            Text("硬體直供，電池零充放電循環耗損")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                }

                // 3. AI 異常耗電兇手即時獵殺卡片
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: anomalyDetector.isAnomalySurgeActive ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(anomalyDetector.isAnomalySurgeActive ? .red : .green)
                        Text("AI 異常吃電兇手即時獵殺（EWMA 動態基準線）")
                            .font(.caption.bold())
                        Spacer()
                        Text("基準功率：\(String(format: "%.1fW", anomalyDetector.dynamicBaselineWatts))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if anomalyDetector.isAnomalySurgeActive && !anomalyDetector.activeCulprits.isEmpty {
                        VStack(spacing: 4) {
                            ForEach(anomalyDetector.activeCulprits) { culprit in
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(culprit.name).font(.caption.bold())
                                        Text("額外消耗 +\(String(format: "%.1fW", culprit.extraWatts)) · 縮短續航 \(culprit.lostBatteryLifeMinutes) 分鐘")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.red)
                                    }
                                    Spacer()
                                    Text("\(String(format: "%.1f%%", culprit.cpuPercent)) CPU")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Button("一鍵獵殺") {
                                        anomalyDetector.terminateCulprit(pid: culprit.id)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.red)
                                    .controlSize(.mini)
                                }
                                .padding(6)
                                .background(Color.red.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    } else {
                        HStack {
                            Text(anomalyDetector.lastDetectionSummary)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(10)
                .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
            }
            .padding(12)
        } label: {
            Label("🧬 使用者習慣自適應優化與 AI 獵殺", systemImage: "sparkles.square.filled.on.square")
                .font(.headline)
        }
        .sheet(isPresented: $showingWeeklyReport) {
            WeeklyReportSheet()
        }
    }
}
