import SwiftUI
import AppKit

// MARK: - 1. Classic Glassy Aurora Orb Skin
struct ClassicSkinView: View {
    let isCharging: Bool
    let percent: Int?
    let emoji: String
    let moodColor: Color
    @Environment(\.colorScheme) private var colorScheme
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            // Outer aura ring (Breathes gently in standby, rapid pulse when charging)
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            moodColor.opacity(isBreathing ? (isCharging ? 0.65 : 0.40) : 0.18),
                            .clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(
                    width: isBreathing ? (isCharging ? 74 : 69) : 63,
                    height: isBreathing ? (isCharging ? 74 : 69) : 63
                )

            // Inner glass circle
            Circle()
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.85))
                .frame(width: 56, height: 56)
                .shadow(
                    color: moodColor.opacity(isBreathing ? (isCharging ? 0.60 : 0.45) : 0.20),
                    radius: isBreathing ? (isCharging ? 10 : 8) : 4,
                    x: 0,
                    y: 3
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    colorScheme == .dark ? Color.white.opacity(0.55) : Color.white.opacity(0.90),
                                    colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                )

            // Character Emoji
            Text(emoji)
                .font(.system(size: 28))

            // Lightning or Sparkle Badge
            Image(systemName: isCharging ? "bolt.fill" : "sparkles")
                .font(.system(size: isCharging ? 11 : 13, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: isCharging ? [.yellow, .green] : [.purple, moodColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .scaleEffect(isBreathing ? (isCharging ? 1.25 : 1.05) : 0.95)
                .shadow(color: isCharging ? Color.green.opacity(isBreathing ? 0.8 : 0.3) : .clear, radius: isBreathing ? 5 : 1)
                .offset(x: 20, y: -20)

            // Battery percentage pill on the bottom
            Text(percent.map { "\($0)%" } ?? "—%")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(moodColor, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.35 : 0.6), lineWidth: 0.5)
                )
                .offset(y: 24)
        }
        .onAppear {
            startBreathing()
        }
        .onChange(of: isCharging) { _ in
            startBreathing()
        }
    }

    private func startBreathing() {
        isBreathing = false
        guard isCharging else {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { isBreathing = true }
            return
        }
        DispatchQueue.main.async {
            withAnimation(Animation.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
    }
}

// MARK: - 2. Retro 8-bit Pixel Battery Monster Skin
struct PixelMonsterSkinView: View {
    let isCharging: Bool
    let isDizzy: Bool
    let percent: Int?
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.88))
                .frame(width: 60, height: 60)
                .shadow(color: Color.green.opacity(isBreathing ? (isCharging ? 0.80 : 0.50) : 0.20), radius: isBreathing ? (isCharging ? 10 : 6) : 3)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isCharging ? Color.green : Color.green.opacity(isBreathing ? 0.8 : 0.4), lineWidth: 1.5)
                )

            VStack(spacing: 2) {
                Text(isDizzy ? "😵" : (isCharging ? "👾" : "👾"))
                    .font(.system(size: 24))
                    .scaleEffect(isBreathing ? 1.06 : 0.95)

                Text(percent.map { "\($0)%" } ?? "—%")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundStyle(isCharging ? Color.green : Color.cyan)
            }

            Circle()
                .fill(isCharging ? Color.yellow : Color.green)
                .frame(width: 6, height: 6)
                .shadow(color: isCharging ? .yellow : .green, radius: isBreathing ? 4 : 1)
                .offset(x: 22, y: -22)
        }
        .onAppear {
            startBreathing()
        }
        .onChange(of: isCharging) { _ in
            startBreathing()
        }
    }

    private func startBreathing() {
        isBreathing = false
        guard isCharging else {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { isBreathing = true }
            return
        }
        DispatchQueue.main.async {
            withAnimation(Animation.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
    }
}

// MARK: - 3. Cyberpunk Techno Core Skin
struct CyberCoreSkinView: View {
    let isCharging: Bool
    let isDizzy: Bool
    let percent: Int?
    @State private var isBreathing = false
    @State private var isRotating = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(LinearGradient(colors: [.cyan, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 62, height: 62)
                .rotationEffect(.degrees(isRotating ? 360 : 0))

            Circle()
                .fill(RadialGradient(colors: [Color.cyan.opacity(isBreathing ? 0.50 : 0.20), Color.black.opacity(0.85)], center: .center, startRadius: 2, endRadius: 28))
                .frame(width: 52, height: 52)
                .shadow(color: .cyan.opacity(isBreathing ? (isCharging ? 0.85 : 0.55) : 0.25), radius: isBreathing ? (isCharging ? 10 : 6) : 3)

            Text(isDizzy ? "🌀" : (isCharging ? "⚛️" : "💠"))
                .font(.system(size: 24))
                .scaleEffect(isBreathing ? 1.08 : 0.95)

            Text(percent.map { "\($0)%" } ?? "—%")
                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                .foregroundStyle(.cyan)
                .padding(.horizontal, 4)
                .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 3))
                .offset(y: 22)
        }
        .onAppear {
            startBreathing()
        }
        .onChange(of: isCharging) { _ in
            startBreathing()
        }
    }

    private func startBreathing() {
        isBreathing = false
        guard isCharging else {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { isBreathing = true }
            return
        }
        DispatchQueue.main.async {
            withAnimation(Animation.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
            withAnimation(Animation.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                isRotating = true
            }
        }
    }
}
