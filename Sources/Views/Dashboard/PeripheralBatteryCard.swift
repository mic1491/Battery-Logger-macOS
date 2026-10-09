import SwiftUI

struct PeripheralBatteryCard: View {
    @ObservedObject private var monitor = PeripheralBatteryMonitor.shared

    init() {}

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "apple.intelligence")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                        Text("Apple 全家桶與藍牙周邊電量")
                            .font(.headline)
                    }
                    Spacer()
                    if monitor.isScanning {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            monitor.refreshPeripherals()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .help("重新掃描已連線的周邊電量")
                    }
                }

                if monitor.peripherals.isEmpty {
                    HStack {
                        Spacer()
                        Text("目前無配對的藍牙週邊或耳機")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                        Spacer()
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(monitor.peripherals) { dev in
                            HStack(spacing: 8) {
                                Image(systemName: dev.iconName)
                                    .font(.system(size: 16))
                                    .foregroundStyle(dev.isConnected ? Color.accentColor : Color.secondary)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(dev.name)
                                        .font(.caption.bold())
                                        .lineLimit(1)
                                    Text(dev.deviceType)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if let pct = dev.batteryPercent {
                                    HStack(spacing: 3) {
                                        Image(systemName: batterySymbolFor(percent: pct))
                                            .font(.caption2)
                                        Text("\(pct)%")
                                            .font(.caption.bold())
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(badgeColorFor(percent: pct).opacity(0.15), in: Capsule())
                                    .foregroundStyle(badgeColorFor(percent: pct))
                                } else {
                                    Text(dev.isConnected ? "已連接" : "離線")
                                        .font(.system(size: 10))
                                        .foregroundStyle(dev.isConnected ? Color.green : Color.secondary.opacity(0.6))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(dev.isConnected ? Color.green.opacity(0.12) : Color.primary.opacity(0.04), in: Capsule())
                                }
                            }
                            .padding(8)
                            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            .padding(4)
        } label: {
            Label("周邊生態系電量", systemImage: "sparkles")
                .font(.headline)
        }
    }

    private func batterySymbolFor(percent: Int) -> String {
        if percent >= 90 { return "battery.100" }
        if percent >= 65 { return "battery.75" }
        if percent >= 40 { return "battery.50" }
        if percent >= 15 { return "battery.25" }
        return "battery.0"
    }

    private func badgeColorFor(percent: Int) -> Color {
        if percent > 50 { return .green }
        if percent > 20 { return .orange }
        return .red
    }
}
