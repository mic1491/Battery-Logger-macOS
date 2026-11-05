import SwiftUI
import AppKit

extension DashboardView {
    // MARK: - Sidebar & Detail Header Components

    @ViewBuilder
    var sidebarView: some View {
        VStack(spacing: 0) {
            // App Branding & Version
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.16))
                        .frame(width: 32, height: 32)
                    Image(systemName: "bolt.batteryblock.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text("Battery Logger")
                            .font(.system(size: 13, weight: .bold))
                        Text(AppVersion.tag)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.blue)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.12), in: Capsule())
                    }
                    Text("智慧電化學保養")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 12)

            // Mini Battery Status Card in Sidebar
            sidebarBatteryWidget
                .padding(.horizontal, 10)
                .padding(.bottom, 14)

            // Navigation Items List
            VStack(alignment: .leading, spacing: 4) {
                Text("導航分頁")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.8))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 2)

                ForEach(DashboardTab.allCases) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selectedTab == tab ? tab.color : tab.color.opacity(0.15))
                                    .frame(width: 26, height: 26)
                                Image(systemName: tab.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(selectedTab == tab ? Color.white : tab.color)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(tab.shortTitle)
                                    .font(.system(size: 12.5, weight: selectedTab == tab ? .bold : .medium))
                                    .foregroundStyle(selectedTab == tab ? Color.primary : Color.primary.opacity(0.85))
                                Text(tab.subtitle)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(selectedTab == tab ? Color.secondary : Color.secondary.opacity(0.7))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selectedTab == tab ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)
                }
            }

            Spacer(minLength: 16)

            Divider()

            // Quick Actions & Utilities at bottom of Sidebar
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    sidebarIconButton(title: "設定", icon: "gearshape") {
                        BatteryLoggerAppDelegate.showPreferencesWindow(model: model)
                    }
                    sidebarIconButton(title: "精靈", icon: "sparkles") {
                        BatteryLoggerAppDelegate.toggleBuddyWindow(model: model)
                    }
                    sidebarIconButton(title: "指南", icon: "book.closed") {
                        showingKnowledge = true
                    }
                    sidebarIconButton(title: "匯出", icon: "square.and.arrow.up") {
                        model.exportDiagnosticReport()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)

                HStack {
                    Text("開發者：Matt")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.secondary.opacity(0.7))
                    Spacer()
                    if UpdateChecker.shared.hasUpdate, let newVer = UpdateChecker.shared.latestVersion {
                        Button {
                            if let url = UpdateChecker.shared.releaseURL {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Text("新版 \(newVer)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.orange)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
        }
    }

    @ViewBuilder
    private var sidebarBatteryWidget: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(model.snapshot.batteryIconColor.opacity(0.16))
                    .frame(width: 38, height: 38)
                Image(systemName: model.snapshot.batterySymbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(model.snapshot.batteryIconColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("\(model.snapshot.percent ?? 0)%")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                    if model.snapshot.charging == true {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.green)
                    }
                    Spacer(minLength: 0)
                    Text("\(model.displayChargeLimit)%")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(model.displayChargeLimit < 100 ? Color.green : Color.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                }

                HStack(spacing: 6) {
                    Text(model.snapshot.healthPercent.map { String(format: "SOH %.0f%%", $0) } ?? "SOH —")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.secondary)
                    Text("•")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.secondary.opacity(0.5))
                    Text(model.snapshot.temperature.map { String(format: "%.1f°C", $0) } ?? "—°C")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func sidebarIconButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                Text(title)
                    .font(.system(size: 9.5))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(title)
    }

    @ViewBuilder
    var detailHeaderView: some View {
        HStack(alignment: .center) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selectedTab.color.opacity(0.15))
                        .frame(width: 32, height: 32)
                    Image(systemName: selectedTab.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(selectedTab.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedTab.title)
                        .font(.title3.bold())
                    Text(selectedTab.subtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                }
            }

            Spacer()

            if UpdateChecker.shared.hasUpdate, let newVer = UpdateChecker.shared.latestVersion {
                Button {
                    if let url = UpdateChecker.shared.releaseURL {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("新版 \(newVer)")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("發現新版本，點擊前往 GitHub 下載更新")
            }

            Button {
                model.refresh()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                    Text("重新整理")
                }
            }
            .controlSize(.small)
            .help("立即重新讀取所有硬體與電池數值")
        }
    }

    @ViewBuilder
    var footerView: some View {
        Text("更新時間：\(model.snapshot.updated.formatted(date: .omitted, time: .standard)) · 資料位於 Library/Application Support/BatteryLogger")
            .font(.caption2).foregroundStyle(Color.secondary.opacity(0.7))
    }
}
