import SwiftUI
import AppKit

struct DashboardView: View {
    @EnvironmentObject var model: BatteryModel
    @ObservedObject private var langManager = LocalizationManager.shared
    @Environment(\.openWindow) private var openWindow
    @State var selectedTab: DashboardTab = .overview
    @State private var showingBatteryDetails = false
    @State private var showingKnowledge = false
    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        VStack(spacing: 0) {
            dashboardHeaderView
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 10)

            Picker("分頁選擇", selection: $selectedTab) {
                ForEach(DashboardTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .overview:
                        overviewTab
                    case .intelligence:
                        intelligenceTab
                    case .diagnostics:
                        diagnosticsTab
                    }

                    Spacer(minLength: 0)
                    footerView
                }
                .padding(20)
            }
        }
        .alert("發生問題", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("好", role: .cancel) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
        .sheet(isPresented: $showingBatteryDetails) {
            BatteryDetailsView(snapshot: model.snapshot)
        }
        .sheet(isPresented: $showingKnowledge) {
            BatteryKnowledgeView()
        }
        .onAppear {
            NSApp.setActivationPolicy(.regular)
        }
        .onDisappear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if let appDelegate = NSApp.delegate as? BatteryLoggerAppDelegate {
                    appDelegate.updateDockStatus()
                }
            }
        }
    }

    // MARK: - Header & Footer

    @ViewBuilder
    private var dashboardHeaderView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tr("APP_TITLE")).font(.title2.bold())
                    Text(AppVersion.tag)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.blue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.12), in: Capsule())

                    if UpdateChecker.shared.hasUpdate, let newVer = UpdateChecker.shared.latestVersion {
                        Button {
                            if let url = UpdateChecker.shared.releaseURL {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.circle.fill")
                                Text("有新版 \(newVer)")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("發現新版本，點擊前往 GitHub 下載更新")
                    }
                }
                HStack(spacing: 6) {
                    Text("即時電化學監測 ＋ 智慧保養").font(.caption).foregroundStyle(Color.secondary)
                    Text("•").foregroundStyle(Color.secondary.opacity(0.4))
                    Text("開發者：Matt").font(.caption.bold()).foregroundStyle(Color.primary)
                }
            }
            Spacer()
            Button {
                BatteryLoggerAppDelegate.showPreferencesWindow(model: model)
            } label: {
                Label("設定", systemImage: "gearshape")
            }
            .controlSize(.small)

            Button {
                model.exportDiagnosticReport()
            } label: {
                Label("匯出", systemImage: "square.and.arrow.up")
            }
            .controlSize(.small)

            Button {
                BatteryLoggerAppDelegate.toggleBuddyWindow(model: model)
            } label: {
                Label("✦ 精靈", systemImage: "sparkles")
            }
            .controlSize(.small)

            Button {
                showingKnowledge = true
            } label: {
                Label("指南", systemImage: "book.closed")
            }
            .controlSize(.small)

            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .controlSize(.small)
            .help("立即重新讀取所有硬體與電池數值")
        }
    }

    @ViewBuilder
    private var footerView: some View {
        Text("更新時間：\(model.snapshot.updated.formatted(date: .omitted, time: .standard)) · 資料位於 Library/Application Support/BatteryLogger")
            .font(.caption2).foregroundStyle(Color.secondary.opacity(0.7))
    }

    // MARK: - Tab 1: ⚡️ 能源概覽

    @ViewBuilder
    var overviewTab: some View {
        heroBatteryCard

        if model.isCalibrationDue && !model.isCalibrating {
            calibrationReminderBanner
        }

        HStack(spacing: 12) {
            metric(model.snapshot.charging == true ? tr("METRIC_CHARGE_W") : tr("METRIC_DISCHARGE_W"),
                   model.snapshot.charging == true
                    ? (model.snapshot.chargeWatts.map { String(format: "%.2f W", $0) } ?? "充電中，電流暫低")
                    : (model.snapshot.dischargeWatts.map { String(format: "%.2f W", $0) } ?? "目前未放電"),
                   icon: model.snapshot.charging == true ? "bolt.fill" : "arrow.down")
            metric(tr("METRIC_LOG_STATUS"), model.recording ? tr("METRIC_LOGGING") : tr("METRIC_NOT_LOGGING"), icon: "waveform.path.ecg")
            metric(tr("METRIC_CPU_TEMP"), model.snapshot.cpuTemperature.map { String(format: "%.1f °C", $0) } ?? "此機型未提供", icon: "thermometer.medium")
        }

        ChargeLimiterCard(model: model)
        BatteryImpactCard(analysis: model.snapshot.impactAnalysis)

        LazyVGrid(columns: columns, spacing: 12) {
            InfoCard(title: "系統硬體規格", icon: "desktopcomputer", rows: [
                ("型號", model.snapshot.model), ("處理器", model.snapshot.processor),
                ("記憶體", model.snapshot.memory), ("macOS", "\(model.snapshot.macOS) (\(model.snapshot.build))"),
                ("App 版本", "\(AppVersion.display) · 開發者：Matt"),
                ("本次開機", model.snapshot.uptime)
            ])
            InfoCard(
                title: "電芯與健康即時狀態",
                icon: model.snapshot.batterySymbol,
                iconColor: model.snapshot.batteryIconColor,
                rows: [
                    ("目前電量", model.snapshot.percent.map { "\($0)%" } ?? "—"),
                    ("健康度 (SOH)", model.snapshot.healthPercent.map { String(format: "%.1f%% (%@/%@ mAh)", $0, model.snapshot.fullCapacity.map(String.init) ?? "—", model.snapshot.designCapacity.map(String.init) ?? "—") } ?? "—"),
                    ("循環與階段", {
                        if let cycles = model.snapshot.cycles {
                            if cycles < 300 { return "\(cycles) 次（青年期）" }
                            else if cycles < 600 { return "\(cycles) 次（穩健中年期）" }
                            else if cycles < 800 { return "\(cycles) 次（成熟後期）" }
                            else { return "\(cycles) 次（高循環期）" }
                        }
                        return "—"
                    }()),
                    ("電芯平衡", model.snapshot.cellBalanceText),
                    ("電壓／電流", "\(model.snapshot.voltage.map(String.init) ?? "—") mV / \(model.snapshot.current.map(String.init) ?? "—") mA"),
                    ("電源狀態", model.snapshot.powerStatusText),
                    ("溫度／功率", "\(model.snapshot.temperature.map { String(format: "%.1f °C", $0) } ?? "—") / \(model.snapshot.batteryPowerWatts.map { String(format: "%+.2f W", $0) } ?? "—")")
                ],
                actionTitle: "深度體檢"
            ) { showingBatteryDetails = true }
        }

        PeripheralBatteryCard()
    }

    @ViewBuilder
    private var calibrationReminderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "gauge.with.needle.fill")
                .font(.title2)
                .foregroundStyle(Color.orange)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("庫侖計精度校準建議")
                        .font(.caption.bold())
                        .foregroundStyle(Color.primary)
                    Text("消弭虛電與跳電誤差")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }
                Text(model.calibrationDueMessage)
                    .font(.caption2)
                    .foregroundStyle(Color.secondary)
            }

            Spacer()

            Button("開始校準引導") {
                selectedTab = .diagnostics
                model.startCalibration()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.orange.opacity(0.25), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var heroBatteryCard: some View {
        GroupBox {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(model.snapshot.batteryIconColor.opacity(0.12))
                        .frame(width: 74, height: 74)

                    Image(systemName: model.snapshot.batterySymbol)
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(model.snapshot.batteryIconColor)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(model.snapshot.percent ?? 0)%")
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.primary)

                        HStack(spacing: 4) {
                            Image(systemName: model.chargerSpeedRating.icon)
                            Text(model.chargerSpeedRating.text)
                        }
                        .font(.caption.bold())
                        .foregroundStyle(model.chargerSpeedRating.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(model.chargerSpeedRating.color.opacity(0.12), in: Capsule())
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 3) {
                            Text("SOH：").font(.caption).foregroundStyle(Color.secondary)
                            Text(model.snapshot.healthPercent.map { String(format: "%.1f%%", $0) } ?? "—")
                                .font(.caption.bold()).foregroundStyle(Color.green)
                        }
                        .help("目前滿充電容量相對於原廠設計容量的健康百分比")

                        Text("•").foregroundStyle(Color.secondary.opacity(0.4))

                        HStack(spacing: 3) {
                            Text("循環：").font(.caption).foregroundStyle(Color.secondary)
                            Text("\(model.snapshot.cycles ?? 0) 次")
                                .font(.caption.bold())
                        }
                        .help("每累積耗損滿 100% 總電量算 1 次循環")

                        Text("•").foregroundStyle(Color.secondary.opacity(0.4))

                        HStack(spacing: 3) {
                            Text("溫度：").font(.caption).foregroundStyle(Color.secondary)
                            Text(model.snapshot.temperature.map { String(format: "%.1f°C", $0) } ?? "—")
                                .font(.caption.bold())
                        }
                        .help("電池內部即時溫度，超過 36°C 建議移至通風處")

                        Text("•").foregroundStyle(Color.secondary.opacity(0.4))

                        HStack(spacing: 3) {
                            Text("壓差：").font(.caption).foregroundStyle(Color.secondary)
                            Text(model.snapshot.cellBalanceText)
                                .font(.caption.bold()).foregroundStyle(Color.blue)
                        }
                        .help("3 串鋰電芯之間的微伏壓差，小於 15mV 為極佳平衡狀態")
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("硬體充電限制")
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)

                    Text("\(model.displayChargeLimit)%")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(model.displayChargeLimit < 100 ? Color.green : Color.secondary)

                    if let badge = model.displayChargeLimitBadge {
                        Text(badge)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(model.isSailingPaused ? Color.cyan : (model.isDischargeOnACActive ? Color.purple : Color.green))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((model.isSailingPaused ? Color.cyan : (model.isDischargeOnACActive ? Color.purple : Color.green)).opacity(0.12), in: Capsule())
                    }
                }
                .padding(.trailing, 6)
            }
            .padding(10)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("目前電量 \(model.snapshot.percent ?? 0)%，健康度 \(model.snapshot.healthPercent.map { String(format: "%.1f%%", $0) } ?? "未知")，循環次數 \(model.snapshot.cycles ?? 0) 次")
    }
}
