import Foundation

/// 睡眠掉電與 DarkWake 守護評估器（整合 PMSetLogParser 與溫度安全門檻）
public enum SleepGuardian {
    public static func buildReport(
        wakeTime: Date,
        sleepStartTime: Date,
        startPercent: Int,
        endPercent: Int,
        wakeTemperature: Double,
        logAnalysis: PMSetLogParser.SleepSessionAnalysis? = nil
    ) -> SleepGuardianReport {
        let durationSec = max(1, wakeTime.timeIntervalSince(sleepStartTime))
        let hours = durationSec / 3600.0
        let pctDrop = max(0, startPercent - endPercent)
        let darkWakes = logAnalysis?.totalDarkWakes ?? 0
        let topReason = logAnalysis?.topReason
        let topProc = logAnalysis?.topProcess

        var advice = "電芯處於超低功耗休眠，睡眠守護良好。"
        var isSafe = true
        var suspectedDarkWake = false

        if darkWakes > 0 || pctDrop >= 5 || (hours > 0 && (Double(pctDrop) / hours) > 1.5) {
            suspectedDarkWake = (darkWakes > 0 || pctDrop >= 5)
            if darkWakes > 0 {
                let wifiCount = logAnalysis?.reasonCounts["EC.ARPT"] ?? 0
                let rtcCount = logAnalysis?.reasonCounts["EC.RTC"] ?? 0
                let procText = topProc.map { "｜主要排程程序：\($0)" } ?? ""
                if pctDrop >= 5 {
                    isSafe = false
                }
                if wifiCount >= rtcCount && wifiCount > 0 {
                    advice = "本次睡眠：DarkWake \(darkWakes) 次（Wi-Fi \(wifiCount)、排程 \(rtcCount)）\(procText)。建議開啟「極致深度睡眠」阻斷休眠連網喚醒。"
                } else {
                    advice = "本次睡眠：DarkWake \(darkWakes) 次（排程 \(rtcCount)、Wi-Fi \(wifiCount)）\(procText)。若掉電偏高建議關閉 Power Nap 或啟用極致深睡。"
                }
            } else {
                isSafe = false
                advice = "⚠️ 休眠掉電達 \(pctDrop)%，主因為 macOS 背景 DarkWake (網路或尋找喚醒)。建議啟用「極致深度睡眠」杜絕漏電。"
            }
        }

        if wakeTemperature >= 35.0 {
            advice = "🔥 喚醒時機身溫度偏高（\(String(format: "%.1f°C", wakeTemperature))），放入電腦包前請確認已完全進入深度睡眠，防範背包悶燒！"
            isSafe = false
        }

        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd HH:mm"
        return SleepGuardianReport(
            date: dateFmt.string(from: wakeTime),
            durationHours: hours,
            drainPercent: pctDrop,
            wakeTemperature: wakeTemperature,
            isSafe: isSafe,
            summary: advice,
            darkWakeSuspected: suspectedDarkWake,
            darkWakeCount: darkWakes,
            topWakeReason: topReason,
            topWakeProcess: topProc
        )
    }
}
