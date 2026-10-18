import AppKit
import SwiftUI

extension FloatingBuddyView {
    @ViewBuilder
    var bubbleGeminiChatView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let resp = model.geminiAiResponse {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.purple)
                        Text(model.buddySkin == .arcReactor ? "J.A.R.V.I.S. (Gemini)" : "AI 管家 (Gemini)")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.purple)
                        Spacer()
                        Button {
                            withAnimation {
                                model.geminiAiResponse = nil
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8))
                                .foregroundStyle(Color.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Text(resp)
                        .font(.system(size: 9))
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(6)
                .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            if model.isGeminiQuerying {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("J.A.R.V.I.S. 正在電化學運算中...")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.secondary)
                }
                .padding(3)
            } else {
                HStack(spacing: 4) {
                    TextField("問問 J.A.R.V.I.S. (Gemini)...", text: $model.geminiAiQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 9))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                        .onSubmit {
                            model.askGemini()
                        }

                    Button {
                        model.askGemini()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(model.geminiAiQuery.isEmpty ? Color.secondary : Color.purple)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.geminiAiQuery.isEmpty)
                }

                HStack(spacing: 3) {
                    Button("🔋 續航評估") {
                        model.askGemini(customPrompt: "請評估我現在這台 Mac 的電量與放電狀態，還能支撐多久？有何省電技巧？")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 7.5))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())

                    Button("🌡️ 電池健檢") {
                        model.askGemini(customPrompt: "請檢查我這台 Mac 目前的電池溫度、SOH 健康度與循環次數是否健康？")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 7.5))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())

                    Button("💡 今晚充飽？") {
                        model.askGemini(customPrompt: "我今晚筆電插著電，建議維持 85% 還是衝到 100%？請以電化學科學角度簡要分析。")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 7.5))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }
        }
        .padding(.vertical, 1)
    }

    @ViewBuilder
    var bubbleIntelligentAlertsView: some View {
        if model.isRogueDrainAlert, let top = model.topEnergyVampires.first {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text("抓到偷電怪獸！")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.red)
                    Spacer()
                    Button("立即終止") {
                        model.terminateVampireApp(pid: top.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.mini)
                }
                Text("「\(top.name)」佔用 \(String(format: "%.0f", top.cpuPercent))% CPU（放電 \(String(format: "%.1f", model.rogueDrainWatts))W）")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .padding(6)
            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }

        if let outing = model.calendarOutingAlert {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(.blue)
                    Text("行事曆預測外出")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.blue)
                    Spacer()
                    Button("衝刺 100%") {
                        model.activateBoostMode()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.mini)
                }
                Text("\(outing.title)（\(outing.timeDescription)）")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .padding(6)
            .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }

        if model.snapshot.externalPower == true, let timeRemaining = model.snapshot.timeToReachLimit(limit: model.displayChargeLimit) {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.green)
                Text(model.snapshot.chargerRatingText)
                    .font(.system(size: 8))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text("至 \(model.displayChargeLimit)%：\(timeRemaining.text)")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.green)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    @ViewBuilder
    var bubbleHeaderView: some View {
        HStack(spacing: 5) {
            Text(moodDetails.title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(moodDetails.color)

            HStack(spacing: 2) {
                Text(model.guardianLevel.stars.prefix(3))
                    .font(.system(size: 8))
                Text("Lv.\(model.guardianLevel.level)")
                    .font(.system(size: 8.5, weight: .bold))
            }
            .foregroundStyle(model.guardianLevel.badgeColor)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(model.guardianLevel.badgeColor.opacity(0.12), in: Capsule())

            Spacer()

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                    isBubbleVisible = false
                    BatteryLoggerAppDelegate.updateBuddyPanelSize(isBubbleVisible: false)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(4)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help("關閉對話泡泡")
        }
    }

    @ViewBuilder
    var bubbleQuoteView: some View {
        if let egg = easterEggText {
            Text(egg)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.purple)
                .padding(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        } else {
            Text(moodDetails.quote)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    var bubbleAdviceBoxView: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: model.careAdvice.icon)
                    .font(.system(size: 9.5, weight: .bold))
                Text(model.careAdvice.actionTitle)
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(model.careAdvice.badgeColor)

            Text(model.careAdvice.actionTip)
                .font(.system(size: 9.5))
                .foregroundStyle(.primary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Text(model.careAdvice.cycleScience)
                .font(.system(size: 8.5))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(model.careAdvice.badgeColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    var bubbleFooterView: some View {
        HStack(spacing: 5) {
            Text(model.snapshot.temperature.map { String(format: "🌡️ %.1f°C", $0) } ?? "")
            Text("上限 \(model.displayChargeLimit)%")
                .bold()
                .foregroundStyle(model.displayChargeLimit < 100 ? .green : .secondary)

            if let badge = model.displayChargeLimitBadge {
                Text(badge)
                    .font(.system(size: 8.5, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.blue.opacity(0.12), in: Capsule())
                    .foregroundStyle(.blue)
            }

            Spacer()

            if model.continuousWorkMinutes >= 30 {
                Text("☕️ \(model.continuousWorkMinutes)m")
                    .font(.system(size: 8.5).monospacedDigit())
                    .foregroundStyle(.brown)
            }

            Button {
                cycleNextSkin()
            } label: {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("切換造型（\(model.buddySkin.displayName)）")

            Button("隱藏") {
                BatteryLoggerAppDelegate.hideBuddyWindow()
            }
            .font(.system(size: 9))
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .font(.system(size: 9.5).monospacedDigit())
        .foregroundStyle(.secondary)
    }

    // MARK: - Interactive Avatar View

    @ViewBuilder
    var interactiveAvatarView: some View {
        avatarViewForCurrentSkin
            .frame(width: 72, height: 72)
            .scaleEffect(unplugBounceScale)
            .offset(y: unplugBounceOffset)
            .rotationEffect(.degrees(pokeFlipDegrees))
            .scaleEffect(isHovering ? 1.05 : 1.0)
            .contentShape(Circle())
            .gesture(windowDragGesture)
            .onTapGesture(count: 2) {
                guard !isDragging else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
                    pokeFlipDegrees += 360
                }
                let maxV = model.snapshot.cellVoltages.max() ?? 3950
                let minV = model.snapshot.cellVoltages.min() ?? 3946
                let cellDelta = max(1, maxV - minV)
                let eggs: [String]
                if model.buddySkin == .arcReactor {
                    eggs = [
                        "🦾 Jarvis: 『Proof that Tony Stark has a heart.』電芯壓差僅 \(cellDelta)mV，方舟反應爐處於巔峰狀態！",
                        "🕶️ Tony Stark: 『賈維斯，有時候你得先學會跑，才能學會飛。』",
                        "⚡️ Jarvis: 『先生，方舟能源輸出已最佳化，Unibeam 單束光炮已準備就緒。』",
                        "🛡️ Jarvis: 『Mark 85 奈米裝甲待命中，反應爐功率輸出一切正常。』",
                        "💥 Tony Stark: 『我就是鋼鐵人（I am Iron Man）。』"
                    ]
                } else if model.buddySkin == .captainShield {
                    eggs = [
                        "🛡️ 隊長：『我可以跟你耗一整天（I can do this all day）。』電芯壓差僅 \(cellDelta)mV，防線固若金湯！",
                        "⚡️ 隊長：『復仇者，集結！（Avengers, assemble!）』",
                        "🛡️ 汎合金特性：完全吸收電壓衝擊與熱應力，80% 保護上限是最堅固的盾牌！",
                        "🇺🇸 隊長：『這塊盾牌象徵自由與堅持，主人今天也請全力以赴！』",
                        "🦾 隊長：『東尼，我們必須團結。』"
                    ]
                } else {
                    eggs = [
                        "✨ 秘密揭露：3 串電芯最大壓差僅 \(cellDelta)mV，均衡度媲美頂級實驗室！",
                        "🥰 今日已在桌面默默守護主人 \(model.continuousWorkMinutes) 分鐘啦！",
                        "🏆 守護評定：當前獲得【\(model.guardianLevel.title)】\(model.guardianLevel.stars) 榮譽認證！",
                        "💡 散熱小密技：把 Mac 底部架高 1 公分，電芯溫度能直接下降 2~3°C 喔！",
                        "⚡️ 戳得好舒服～本精靈滿電待命，隨時準備陪您衝刺下一個專案！"
                    ]
                }
                easterEggText = eggs.randomElement()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                    isBubbleVisible = true
                    BatteryLoggerAppDelegate.updateBuddyPanelSize(isBubbleVisible: true)
                }
            }
            .onTapGesture(count: 1) {
                guard !isDragging else { return }
                easterEggText = nil
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                    isBubbleVisible.toggle()
                    BatteryLoggerAppDelegate.updateBuddyPanelSize(isBubbleVisible: isBubbleVisible)
                }
            }
            .onHover { hovering in
                isHovering = hovering
                if hovering {
                    NSCursor.openHand.push()
                    if isDocked, let panel = BatteryLoggerAppDelegate.buddyPanel, let screen = panel.screen ?? NSScreen.main {
                        let visible = screen.visibleFrame
                        if panel.frame.minX < visible.minX {
                            panel.setFrameOrigin(NSPoint(x: visible.minX + 8, y: panel.frame.minY))
                        } else if panel.frame.maxX > visible.maxX {
                            panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 8, y: panel.frame.minY))
                        }
                    }
                } else {
                    NSCursor.pop()
                }
            }
            .help("單擊展開提醒 · 雙擊戳戳旋轉彩蛋 · 長按隨意拖曳")
    }

    // MARK: - 5 Distinct Visual Avatar Skins

    @ViewBuilder
    var avatarViewForCurrentSkin: some View {
        Group {
            switch model.buddySkin {
            case .classic:
                ClassicSkinView(
                    isCharging: isCharging,
                    percent: model.snapshot.percent,
                    emoji: moodDetails.emoji,
                    moodColor: moodDetails.color
                )
            case .pixelMonster:
                PixelMonsterSkinView(
                    isCharging: isCharging,
                    isDizzy: isDizzy,
                    percent: model.snapshot.percent
                )
            case .cyberCore:
                CyberCoreSkinView(
                    isCharging: isCharging,
                    isDizzy: isDizzy,
                    percent: model.snapshot.percent
                )
            case .arcReactor:
                ArcReactorSkinView(
                    isCharging: isCharging,
                    percent: model.snapshot.percent
                )
            case .captainShield:
                CaptainShieldSkinView(
                    isCharging: isCharging,
                    percent: model.snapshot.percent
                )
            }
        }
        .id(model.buddySkin)
    }
}
