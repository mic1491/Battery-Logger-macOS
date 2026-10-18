import SwiftUI

extension BatteryModel {
    struct BatteryCareAdvice {
        let actionTitle: String
        let actionTip: String
        let cycleScience: String
        let badgeColor: Color
        let icon: String
    }

    var careAdvice: BatteryCareAdvice {
        let pct = snapshot.percent ?? 50
        let isChg = snapshot.charging == true
        let hasAC = snapshot.externalPower == true
        let limit = chargeLimit ?? 100

        if hasAC {
            if isChg {
                if pct < 80 {
                    return BatteryCareAdvice(
                        actionTitle: "充電中 · 建議充至 80%~85%",
                        actionTip: "目前電量 \(pct)%，建議保持 80%~85% 上限。充至 80% 即可滿足大半天，電芯內阻最低。",
                        cycleScience: "💡 循環知識：淺充不會多計 1 次循環！從 30% 充到 80%（僅耗 50% 額度），需充放兩次才算 1 個循環。隨用隨充比用完才充更能保護電極結構。",
                        badgeColor: .blue,
                        icon: "bolt.badge.checkmark.fill"
                    )
                } else {
                    return BatteryCareAdvice(
                        actionTitle: "已達黃金區間 · 旁路保護",
                        actionTip: "電量已達 \(pct)%，建議維持 80%~85% 上限。系統將自動切入電源旁路供電，電池完全免負擔！",
                        cycleScience: "💡 循環知識：當鎖在 80% 旁路供電時，電源線直接驅動主機板，電池不放電也不充電，循環計數器「完全靜止」！",
                        badgeColor: .green,
                        icon: "shield.lefthalf.filled"
                    )
                }
            } else {
                if pct >= 98 && limit >= 98 {
                    return BatteryCareAdvice(
                        actionTitle: "100% 飽和高壓待機",
                        actionTip: "長期待在 100% 飽和狀態會使電芯處於 4.3V 高壓。若無需外出，強烈建議點擊「85% 限制」幫電池解壓。",
                        cycleScience: "💡 循環知識：長年插電 100% 待機雖然循環計數器增加極少，但持續高電壓（4.3V+）會加速電解液氧化分解。限制在 80%~85% 可延長 2~3 倍壽命。",
                        badgeColor: .orange,
                        icon: "exclamationmark.shield.fill"
                    )
                } else {
                    return BatteryCareAdvice(
                        actionTitle: "旁路供電保護中",
                        actionTip: "已在 \(pct)% 啟動保護，目前由外接電源直供系統運作，電芯處於超舒適的靜止休眠。",
                        cycleScience: "💡 循環知識：旁路模式下循環次數完全不增加，是保護電池健康的最佳狀態。",
                        badgeColor: .green,
                        icon: "checkmark.seal.fill"
                    )
                }
            }
        } else {
            if pct <= 20 {
                return BatteryCareAdvice(
                    actionTitle: "電量偏低 · 避免深度過放",
                    actionTip: "電量只剩 \(pct)%，建議盡快接上電源！鋰電池應避免低於 20%，過放會造成電極晶格永久損傷。",
                    cycleScience: "💡 增加循環的元兇：把電池「完全用乾到 0% 才充」是最傷的深度循環！深度過放會引發銅箔析出。在 20%~30% 就隨手補電能成倍延長壽命。",
                    badgeColor: .red,
                    icon: "battery.25"
                )
            } else if pct <= 45 {
                return BatteryCareAdvice(
                    actionTitle: "建議接電補至 80%（淺充保護）",
                    actionTip: "目前電量 \(pct)%，身旁若有電源，建議接上並充至 80%~85%。「淺充淺放」（30%~80%）能使電芯應力降到最低。",
                    cycleScience: "💡 循環知識：從 \(pct)% 充至 80% 僅累積 \((80 - pct))% 吞吐量，不會跳 1 次循環！累計滿 100% 才算一次循環，少吃多餐是長壽關鍵。",
                    badgeColor: .cyan,
                    icon: "arrow.up.heart.fill"
                )
            } else {
                return BatteryCareAdvice(
                    actionTitle: "健康放電中",
                    actionTip: "目前電量 \(pct)%，處於健康放電區間。出門請安心使用，降至 20%~30% 前再行補電即可。",
                    cycleScience: "💡 循環知識：放電是累計計算的（例：今日用 40%，明日用 60%，合起來才算第 1 次循環）。",
                    badgeColor: .purple,
                    icon: "leaf.fill"
                )
            }
        }
    }

    var chargerSpeedRating: (icon: String, text: String, color: Color) {
        guard snapshot.externalPower == true else {
            return ("battery.100", "電池供電中", .secondary)
        }
        let watts = snapshot.chargeWatts ?? 0
        if watts >= 55.0 {
            return ("bolt.fill", String(format: "滿血極速快充 (%.0fW)", watts), .green)
        } else if watts >= 18.0 {
            return ("bolt", String(format: "穩定常速充電 (%.0fW)", watts), .blue)
        } else if watts > 0 {
            return ("drop.fill", String(format: "微瓦慢充 (%.1fW)", watts), .orange)
        } else {
            return ("cable.connector", "旁路供電 (0W 待機)", .purple)
        }
    }

    var timeToLimitEstimate: String? {
        guard snapshot.charging == true, let watts = snapshot.chargeWatts, watts > 2.0 else { return nil }
        let currentPct = snapshot.percent ?? 50
        let targetLimit = displayChargeLimit
        guard currentPct < targetLimit else { return nil }

        let nominalWh: Double = 70.0
        let pctNeeded = Double(targetLimit - currentPct) / 100.0
        let neededWh = nominalWh * pctNeeded
        let hours = neededWh / watts
        let minutes = max(1, Int(hours * 60.0))
        if minutes >= 60 {
            return "\(minutes / 60) 小時 \(minutes % 60) 分"
        }
        return "\(minutes) 分鐘"
    }

    var isHighDischargeSpike: Bool {
        snapshot.externalPower == false && (snapshot.dischargeWatts ?? 0) >= 22.0
    }

    var continuousWorkMinutes: Int {
        Int(Date().timeIntervalSince(sessionStartTime) / 60.0)
    }

    struct GuardianLevel {
        let title: String
        let level: Int
        let stars: String
        let description: String
        let badgeColor: Color
    }

    var guardianLevel: GuardianLevel {
        var score = 0
        let pct = snapshot.percent ?? 50
        let temp = snapshot.temperature ?? 25.0
        let health = snapshot.healthPercent ?? 100.0

        if health >= 90.0 { score += 2 } else if health >= 80.0 { score += 1 }
        if displayChargeLimit <= 90 { score += 1 }
        if temp < 35.0 { score += 1 }
        if pct >= 20 { score += 1 }

        switch score {
        case 5:
            return GuardianLevel(title: "傳奇電芯守護神", level: 5, stars: "★★★★★", description: "完美保養習慣！電壓、溫度與上限控制無懈可擊！", badgeColor: .yellow)
        case 4:
            return GuardianLevel(title: "黃金電芯守護者", level: 4, stars: "★★★★☆", description: "保養得非常出色，電池正處於極長壽健康週期！", badgeColor: .green)
        case 3:
            return GuardianLevel(title: "進階能源護衛", level: 3, stars: "★★★☆☆", description: "用電習慣良好，記得避免溫度過高或長年 100% 待機。", badgeColor: .blue)
        case 2:
            return GuardianLevel(title: "初級電池夥伴", level: 2, stars: "★★☆☆☆", description: "建議開啟 85% 充電上限，並在電量降至 25% 前隨手補電。", badgeColor: .orange)
        default:
            return GuardianLevel(title: "新手電量見習生", level: 1, stars: "★☆☆☆☆", description: "請避免將電池用到 0% 關機，善用淺充淺放保護電芯！", badgeColor: .red)
        }
    }
}
