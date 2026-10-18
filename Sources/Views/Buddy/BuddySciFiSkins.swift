import SwiftUI

// MARK: - 4. Iron Man Arc Reactor Skin
struct ArcReactorSkinView: View {
    let isCharging: Bool
    let percent: Int?
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            // 1. High-energy Unibeam aura & Standby Breathing Plasma Halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.12, green: 0.85, blue: 1.0).opacity(isBreathing ? (isCharging ? 0.85 : 0.45) : (isCharging ? 0.35 : 0.12)),
                            Color.cyan.opacity(isBreathing ? (isCharging ? 0.45 : 0.22) : 0.05),
                            .clear
                        ],
                        center: .center,
                        startRadius: 16,
                        endRadius: 38
                    )
                )
                .frame(
                    width: isBreathing ? (isCharging ? 76 : 70) : (isCharging ? 66 : 62),
                    height: isBreathing ? (isCharging ? 76 : 70) : (isCharging ? 66 : 62)
                )

            // 2. Heavy Titanium / Gold Alloy Housing
            Circle()
                .fill(Color(red: 0.07, green: 0.09, blue: 0.13))
                .frame(width: 58, height: 58)
                .shadow(
                    color: Color.cyan.opacity(isBreathing ? (isCharging ? 0.90 : 0.65) : 0.25),
                    radius: isBreathing ? (isCharging ? 10 : 6) : 2.5
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.88, green: 0.68, blue: 0.28),
                                    Color(red: 0.32, green: 0.37, blue: 0.44)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                )

            // 3. 10 Segmented Magnetic Confinement Coils around perimeter
            ForEach(0..<10) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.96, green: 0.62, blue: 0.25),
                                Color(red: 0.65, green: 0.35, blue: 0.15)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 3.5, height: 6.5)
                    .offset(y: -23)
                    .rotationEffect(.degrees(Double(i) * 36.0 + (isCharging && isBreathing ? 3.0 : 0.0)))
            }

            // 4. 10 Inter-coil Cyan Plasma Micro-Discharge Nodes (Breathing Spark Gaps)
            ForEach(0..<10) { i in
                Circle()
                    .fill(Color.cyan)
                    .frame(width: 2.2, height: 2.2)
                    .shadow(
                        color: .cyan,
                        radius: isBreathing ? (isCharging ? 3 : 2) : 0.5
                    )
                    .opacity(isBreathing ? (isCharging ? 1.0 : 0.90) : 0.20)
                    .offset(y: -23)
                    .rotationEffect(.degrees(Double(i) * 36.0 + 18.0))
            }

            // 5. Glowing Cyan Energy Laser Arc Ring
            Circle()
                .stroke(
                    Color.cyan.opacity(isBreathing ? (isCharging ? 1.0 : 0.95) : 0.45),
                    lineWidth: isBreathing ? (isCharging ? 2.2 : 1.8) : 1.2
                )
                .frame(width: 36, height: 36)
                .shadow(
                    color: .cyan.opacity(isBreathing ? (isCharging ? 0.95 : 0.85) : 0.25),
                    radius: isBreathing ? (isCharging ? 8 : 5) : 2
                )

            // 6. Center Palladium / Vibranium Triangular Core with Unibeam lens
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white,
                                Color(red: 0.10, green: 0.85, blue: 1.0),
                                Color(red: 0.02, green: 0.40, blue: 0.80)
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: 12
                        )
                    )
                    .frame(width: 22, height: 22)
                    .scaleEffect(isBreathing ? (isCharging ? 1.15 : 1.06) : 0.94)
                    .shadow(
                        color: Color.cyan,
                        radius: isBreathing ? (isCharging ? 12 : 7) : 2.5
                    )

                Image(systemName: "triangle.fill")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Color(red: 0.06, green: 0.10, blue: 0.15))
                    .rotationEffect(.degrees(180))

                Circle()
                    .fill(Color.white)
                    .frame(width: 4.5, height: 4.5)
                    .scaleEffect(isBreathing ? (isCharging ? 1.4 : 1.25) : 0.8)
                    .shadow(
                        color: .white,
                        radius: isBreathing ? (isCharging ? 4 : 3) : 1
                    )
            }

            // 7. Bottom Mark / Arc HUD Readout
            Text(percent.map { "ARC \($0)%" } ?? "ARC —%")
                .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.cyan)
                .padding(.horizontal, 4)
                .padding(.vertical, 0.5)
                .background(Color.black.opacity(0.85), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color.cyan.opacity(isBreathing ? 0.85 : 0.35), lineWidth: 0.5)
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

// MARK: - 5. Captain America Vibranium Energy Shield Skin
struct CaptainShieldSkinView: View {
    let isCharging: Bool
    let percent: Int?
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [Color.red, Color.blue, Color.white],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isCharging ? (isBreathing ? 2.5 : 1.0) : (isBreathing ? 1.2 : 0.4)
                )
                .frame(
                    width: isBreathing ? (isCharging ? 76 : 68) : (isCharging ? 64 : 62),
                    height: isBreathing ? (isCharging ? 76 : 68) : (isCharging ? 64 : 62)
                )
                .opacity(isBreathing ? (isCharging ? 0.85 : 0.35) : (isCharging ? 0.25 : 0.10))

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.92, green: 0.15, blue: 0.18),
                            Color(red: 0.65, green: 0.08, blue: 0.10)
                        ],
                        center: .center,
                        startRadius: 24,
                        endRadius: 30
                    )
                )
                .frame(width: 60, height: 60)
                .shadow(
                    color: Color.red.opacity(isBreathing ? (isCharging ? 0.70 : 0.45) : 0.20),
                    radius: isBreathing ? (isCharging ? 8 : 5) : 2.5
                )

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.95, green: 0.96, blue: 0.98),
                            Color(red: 0.78, green: 0.80, blue: 0.84)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 48, height: 48)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.92, green: 0.15, blue: 0.18),
                            Color(red: 0.65, green: 0.08, blue: 0.10)
                        ],
                        center: .center,
                        startRadius: 14,
                        endRadius: 20
                    )
                )
                .frame(width: 36, height: 36)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.12, green: 0.38, blue: 0.82),
                            Color(red: 0.05, green: 0.18, blue: 0.48)
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: 12
                    )
                )
                .frame(width: 24, height: 24)

            Image(systemName: "star.fill")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, Color(red: 0.82, green: 0.85, blue: 0.90)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .scaleEffect(isBreathing ? (isCharging ? 1.15 : 1.05) : 0.95)
                .shadow(color: .white.opacity(isBreathing ? (isCharging ? 0.9 : 0.6) : 0.25), radius: isBreathing ? 4 : 1.5)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.35), Color.clear, Color.black.opacity(0.25)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 60, height: 60)
                .allowsHitTesting(false)

            Text(percent.map { "CAP \($0)%" } ?? "CAP —%")
                .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 0.5)
                .background(Color(red: 0.08, green: 0.18, blue: 0.45).opacity(0.9), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color.red.opacity(isBreathing ? 0.85 : 0.45), lineWidth: 0.5)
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
