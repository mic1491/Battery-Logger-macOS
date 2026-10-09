import SwiftUI

public struct AppleCareRadarCard: View {
    @ObservedObject private var radar = AppleCareRadarService.shared
    @ObservedObject var model: BatteryModel

    @State private var showingDatePicker = false

    init(model: BatteryModel) {
        self.model = model
    }

    public var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                // Header
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.title3)
                            .foregroundStyle(Color.orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("AppleCare+ 出保雷達 ＆ 免費換新精算師")
                                .font(.headline)
                            Text("官方條款：SOH < 80% 免費更換原廠全新電池與鍵盤總成（價值約 NT$ 7,500）")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let f = radar.forecast {
                        HStack(spacing: 4) {
                            Image(systemName: f.claimConfidence.icon)
                            Text(f.claimConfidence.rawValue)
                        }
                        .font(.caption.bold())
                        .foregroundStyle(f.claimConfidence.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(f.claimConfidence.color.opacity(0.12), in: Capsule())
                    }
                }

                Divider()

                if let f = radar.forecast {
                    // Metrics Grid
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("目前 SOH 健康度").font(.caption2).foregroundStyle(.secondary)
                            Text(String(format: "%.1f%%", f.currentSOH))
                                .font(.title3.monospacedDigit().bold())
                                .foregroundStyle(f.currentSOH <= 80 ? Color.green : Color.primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("出保目標門檻").font(.caption2).foregroundStyle(.secondary)
                            Text("79.5%")
                                .font(.title3.monospacedDigit().bold())
                                .foregroundStyle(Color.orange)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("預估降至 79% 日期").font(.caption2).foregroundStyle(.secondary)
                            Text(f.daysUntilTarget == 0 ? "已達成門檻" : f.estimatedTargetDate.formatted(date: .numeric, time: .omitted))
                                .font(.subheadline.bold())
                                .foregroundStyle(f.willReachBeforeExpiry ? Color.green : Color.primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("保固到期日").font(.caption2).foregroundStyle(.secondary)
                            Text(f.appleCareExpiryDate.formatted(date: .numeric, time: .omitted))
                                .font(.subheadline.bold())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                    }

                    // Recommendation & Action advice
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.max.fill")
                            .foregroundStyle(Color.orange)
                            .font(.caption)
                            .padding(.top, 2)
                        Text(f.recommendation)
                            .font(.caption)
                            .foregroundStyle(.primary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }

                // Expiry Setting Toolbar
                HStack(spacing: 8) {
                    Text("設定您的 AppleCare+ 到期日：")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    DatePicker("", selection: $radar.expiryDate, displayedComponents: .date)
                        .labelsHidden()
                        .controlSize(.small)
                        .onChange(of: radar.expiryDate) { _ in
                            radar.calculateForecast(currentSOH: model.snapshot.healthPercent, cycles: model.snapshot.cycles)
                        }

                    Spacer()

                    Button("+1 年") {
                        radar.setQuickExpiry(yearsFromNow: 1)
                        radar.calculateForecast(currentSOH: model.snapshot.healthPercent, cycles: model.snapshot.cycles)
                    }
                    .controlSize(.mini)

                    Button("+2 年") {
                        radar.setQuickExpiry(yearsFromNow: 2)
                        radar.calculateForecast(currentSOH: model.snapshot.healthPercent, cycles: model.snapshot.cycles)
                    }
                    .controlSize(.mini)

                    Button("+3 年") {
                        radar.setQuickExpiry(yearsFromNow: 3)
                        radar.calculateForecast(currentSOH: model.snapshot.healthPercent, cycles: model.snapshot.cycles)
                    }
                    .controlSize(.mini)
                }
            }
            .padding(4)
        } label: {
            Label("AppleCare+ 權益最大化雷達", systemImage: "sparkles")
                .font(.headline)
        }
        .onAppear {
            radar.calculateForecast(currentSOH: model.snapshot.healthPercent, cycles: model.snapshot.cycles)
        }
        .onChange(of: model.snapshot.healthPercent) { newSOH in
            radar.calculateForecast(currentSOH: newSOH, cycles: model.snapshot.cycles)
        }
    }
}
