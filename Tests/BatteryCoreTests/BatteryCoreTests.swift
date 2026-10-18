import Foundation
import Testing
@testable import BatteryCore

@Suite("BatteryCore Unit Tests")
struct BatteryCoreTests {
    @Test("AppVersion Semantic Comparison")
    func testAppVersionSemanticComparison() {
        #expect(AppVersion.isNewer(remote: "v2.0.10", than: "2.0.2"))
        #expect(!AppVersion.isNewer(remote: "v2.0.1", than: "2.0.1"))
        #expect(!AppVersion.isNewer(remote: "v2.0.0", than: "2.0.1"))
        #expect(AppVersion.isNewer(remote: "v2.1.0", than: "2.0.99"))
    }

    @Test("Kalman SOH Filter Convergence")
    func testKalmanSOHFilter() {
        var filter = KalmanSOHFilter(initialSOH: 95.0, initialCovariance: 1.0, processNoiseQ: 0.0001, measurementNoiseR: 0.45)
        let inputs: [Double] = [94.0, 94.2, 93.8, 94.1, 94.0]
        var last = 95.0
        for raw in inputs {
            last = filter.update(rawSOH: raw, temperatureC: 25.0)
        }
        #expect(abs(last - 94.09) <= 0.05)
        #expect(filter.estimationErrorCovariance < 0.1)
    }

    @Test("Arrhenius Aging Model Stress Factor")
    func testArrheniusAgingModel() {
        let baseline = ArrheniusAgingModel.evaluate(temperatureC: 25.0, batteryPercent: 50, isPlugged: true)
        #expect(abs(baseline.thermalFactor - 1.0) <= 0.01)
        #expect(abs(baseline.voltageFactor - 1.0) <= 0.01)
        #expect(baseline.category == .optimal)

        let highStress = ArrheniusAgingModel.evaluate(temperatureC: 40.0, batteryPercent: 100, isPlugged: true)
        #expect(highStress.thermalFactor > 3.0)
        #expect(highStress.voltageFactor > 3.0)
        #expect(highStress.category == .critical)
    }

    @Test("EWMA Power Anomaly Detector")
    func testEWMAAnomalyDetector() {
        var detector = EWMAAnomalyDetector(initialBaselineWatts: 6.8, alpha: 0.15, anomalyThresholdRatio: 1.75, minimumSurgeDeltaWatts: 4.5)
        let normal = detector.evaluate(dischargeWatts: 7.2)
        #expect(!normal.isSurge)
        #expect(abs(normal.baselineWatts - 6.86) <= 0.01)

        let surge = detector.evaluate(dischargeWatts: 15.0)
        #expect(surge.isSurge)
        #expect(surge.surgeCount == 1)
        #expect(abs(surge.baselineWatts - 6.86) <= 0.01)
    }

    @Test("AppleCare Radar Linear Projection")
    func testAppleCareRadarProjection() {
        let refDate = ISO8601DateFormatter().date(from: "2026-10-18T00:00:00Z")!
        let expiry = Calendar.current.date(byAdding: .day, value: 365, to: refDate)!

        let eligible = AppleCareRadar.evaluate(currentSOH: 79.2, cycles: 420, expiryDate: expiry, referenceDate: refDate)
        #expect(eligible.daysUntilTarget == 0)
        #expect(eligible.willReachBeforeExpiry)
        #expect(eligible.confidence == .high)

        let healthy = AppleCareRadar.evaluate(currentSOH: 95.0, cycles: 120, expiryDate: expiry, referenceDate: refDate)
        #expect(!healthy.willReachBeforeExpiry)
        #expect(healthy.confidence == .unlikely)
    }

    @Test("PMSet Log Parser Appendix B Sample")
    func testPMSetLogParserAppendixBSample() {
        let sampleLog = """
        2026-10-10 23:30:53 +0800 Sleep               \tEntering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:68%) 6 secs
        2026-10-10 23:30:59 +0800 DarkWake            \tDarkWake from Deep Idle [CDN] : due to EC.ARPT/Maintenance Using BATT (Charge:68%) 11 secs
        2026-10-10 23:31:10 +0800 Sleep               \tEntering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active Using Batt (Charge:68%) 1732 secs
        2026-10-10 23:31:19 +0800 Wake Requests       \t[process=mDNSResponder request=Maintenance deltaSecs=7191 wakeAt=2026-10-11 01:31:10 info="upkeep wake"] [process=powerd request=TCPKATurnOff deltaSecs=43234 wakeAt=2026-10-11 11:31:53] [process=powerd request=CSPNEvaluation deltaSecs=7219 wakeAt=2026-10-11 01:31:38] [*process=powerd request=UserWake deltaSecs=1721 wakeAt=2026-10-11 00:00:00 info="com.apple.alarm.user-visible-com.apple.donotdisturb.server.ScheduleLifetimeMonitor.timer,437"]
        2026-10-11 00:00:02 +0800 DarkWake            \tDarkWake from Deep Idle [CDN] : due to EC.RTC/Maintenance Using BATT (Charge:68%) 45 secs
        2026-10-11 00:00:47 +0800 Sleep               \tEntering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active Using Batt (Charge:63%) 3837 secs
        2026-10-11 01:31:15 +0800 DarkWake            \tDarkWake from Deep Idle [CDN] : due to EC.SleepTimer/SleepTimer Using BATT (Charge:62%) 5 secs
        2026-10-11 03:31:26 +0800 DarkWake            \tDarkWake from Standby [CDN] : due to EC.RTC/Maintenance Using BATT (Charge:61%) 45 secs
        2026-10-11 05:27:18 +0800 DarkWake            \tDarkWake from Standby [CDN] : due to EC.ARPT/Maintenance Using BATT (Charge:60%) 45 secs
        2026-10-11 07:53:58 +0800 Wake                \tWake from Standby [CDNVA] : due to EC.RTC/UserActivity Assertion Using BATT (Charge:59%)
        """

        let parsed = PMSetLogParser.parse(logText: sampleLog)
        #expect(parsed.startChargePercent == 68)
        #expect(parsed.endChargePercent == 59)
        #expect(parsed.drainPercent == 9)
        #expect(parsed.totalDarkWakes == 5)
        #expect(parsed.reasonCounts["EC.ARPT"] == 2)
        #expect(parsed.reasonCounts["EC.RTC"] == 2)
        #expect(parsed.reasonCounts["EC.SleepTimer"] == 1)
        #expect(parsed.wakeRequestProcesses["mDNSResponder"] == 1)
        #expect(parsed.wakeRequestProcesses["powerd"] == 3)
        #expect(parsed.tcpKeepAliveActive)
    }

    @Test("CSV Escaping, Parsing, and 90-day Health History Rotation")
    func testCSVAndHealthHistoryRotation() {
        let line = "\"2026-10-18T10:00:00Z\",\"MacBookPro16,2\",\"15.8.1\",\"24H32\",\"85\",\"4320\",\"5086\",\"11400\",\"-1250\",\"14.2500\",\"1.23450\",\"120\",\"31.2\",\"正常, 良好\",\"false\",\"false\",\"sample (\"\"quoted\"\")\",\"-14.2500\",\"52.1\""
        let cols = CSVSessionLogger.parseCSVLine(line)
        #expect(cols.count == 19)
        #expect(cols[1] == "MacBookPro16,2")
        #expect(cols[13] == "正常, 良好")
        #expect(cols[16] == "sample (\"quoted\")")

        let ref = ISO8601DateFormatter().date(from: "2026-10-18T00:00:00Z")!
        let oldRecord = BatteryDailyHealthRecord(date: "2026-01-01", percent: 80, health: 92.0, fullCapacity: 4600, designCapacity: 5000, cycles: 100, maxMvDiff: 4, temperature: 28.0)
        let recentRecord = BatteryDailyHealthRecord(date: "2026-10-17", percent: 80, health: 91.5, fullCapacity: 4575, designCapacity: 5000, cycles: 120, maxMvDiff: 5, temperature: 29.0)
        let pruned = HealthHistoryStore.pruneExpiredRecords([oldRecord, recentRecord], referenceDate: ref)
        #expect(pruned.count == 1)
        #expect(pruned.first?.date == "2026-10-17")
    }

    @Test("Native SystemInfoReader sysctlbyname")
    func testSystemInfoReaderNativeSysctl() {
        let details = SystemInfoReader.readSystemDetails()
        #expect(!details.model.isEmpty)
        #expect(!details.memory.isEmpty)
        #expect(!details.macOS.isEmpty)
    }
}
