import SwiftUI

struct WeeklyReportSheet: View {
    @ObservedObject var reportService = WeeklyBatteryReportService.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.doc.horizontal.fill")
                        .font(.title2)
                        .foregroundStyle(.purple)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("每週個人化電池健康診斷週報")
                            .font(.headline)
                        if let rep = reportService.latestReport {
                            Text("統計週期：\(rep.weekDateRangeString)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Button("關閉") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)
            .background(Color.primary.opacity(0.04))

            Divider()

            ScrollView {
                if let report = reportService.latestReport {
                    VStack(alignment: .leading, spacing: 16) {
                        // 1. 總評分 Hero
                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .stroke(Color.purple.opacity(0.15), lineWidth: 8)
                                    .frame(width: 78, height: 78)
                                Circle()
                                    .trim(from: 0, to: CGFloat(report.overallHealthScore) / 100.0)
                                    .stroke(Color.purple, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 78, height: 78)
                                Text("\(report.overallHealthScore)")
                                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.purple)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("本週電池綜合健康指數")
                                    .font(.subheadline.bold())
                                Text("結合熱能應力、高電壓停留時間、循環磨損與作息自適應調度綜合評定。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.purple.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                        // 2. 本週核心指標九宮格
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            metricBox(title: "期間循環增量", value: report.totalCyclesBurned.map { String(format: "%.0f 次", $0) } ?? "資料不足", subtitle: "依 \(report.daysOfData) 天紀錄", icon: "arrow.triangle.2.circlepath")
                            metricBox(title: "平均溫度", value: report.averageTemperatureC.map { String(format: "%.1f°C", $0) } ?? "—", subtitle: "最高 \(report.maxTemperatureC.map { String(format: "%.1f°C", $0) } ?? "—")", icon: "thermometer.medium")
                            metricBox(title: "插電時段比例", value: String(format: "%.0f%%", report.plugInDeskRatioPercent), subtitle: "作息學習中", icon: "desktopcomputer")
                        }

                        // 3. AppleCare+ 80% 出保雷達進度
                        VStack(alignment: .leading, spacing: 6) {
                            Label("AppleCare+ 出保雷達追蹤", systemImage: "shield.lefthalf.filled.badge.checkmark")
                                .font(.subheadline.bold())
                                .foregroundStyle(.blue)
                            Text(report.appleCareStatusSummary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))

                        // 4. AI 個人化保養策略
                        VStack(alignment: .leading, spacing: 8) {
                            Label("AI 專屬電化學保養建議", systemImage: "sparkles")
                                .font(.subheadline.bold())
                                .foregroundStyle(.purple)

                            ForEach(report.aiPersonalizedAdvice, id: \.self) { tip in
                                HStack(alignment: .top, spacing: 8) {
                                    Circle()
                                        .fill(Color.purple)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 6)
                                    Text(tip)
                                        .font(.callout)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .padding(20)
                } else {
                    ProgressView("正在彙整每週電池資料...").padding(40)
                }
            }
        }
        .frame(width: 560, height: 540)
    }

    private func metricBox(title: String, value: String, subtitle: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon).foregroundStyle(.secondary).font(.caption2)
                Text(title).font(.caption2).foregroundStyle(.secondary)
            }
            Text(value).font(.subheadline.bold()).foregroundStyle(.primary)
            Text(subtitle).font(.system(size: 9.5)).foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }
}
