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

    final class LimitRecorder: @unchecked Sendable {
        var limit: Int?
    }

    @Test("Intel BCLM Controller Clamping and Delegation")
    func testIntelBCLMController() async {
        let recorder = LimitRecorder()
        let controller = IntelBCLMController(
            setLimitHandler: { limit in
                recorder.limit = limit
                return (true, nil)
            },
            setDischargeHandler: { _ in (true, nil) }
        )
        #expect(controller.architectureName.contains("Intel"))
        let r1 = await controller.setChargeLimit(85)
        #expect(r1.success)
        #expect(recorder.limit == 85)

        _ = await controller.setChargeLimit(120)
        #expect(recorder.limit == 100)

        _ = await controller.setChargeLimit(30)
        #expect(recorder.limit == 50)
    }

    @Test("Apple Silicon Closed Loop Controller Hysteresis")
    func testAppleSiliconControllerHysteresis() {
        let controller = AppleSiliconController(
            hysteresisPercent: 3,
            setLimitHandler: { _ in (true, nil) },
            setInhibitHandler: { _ in (true, nil) },
            setDischargeHandler: { _ in (true, nil) }
        )
        #expect(controller.architectureName.contains("Apple Silicon"))

        // 1. Above or at limit -> Inhibit
        #expect(controller.evaluateClosedLoop(currentPercent: 85, targetLimit: 85, currentlyInhibited: false))
        #expect(controller.evaluateClosedLoop(currentPercent: 86, targetLimit: 85, currentlyInhibited: false))

        // 2. Below limit - hysteresis (85 - 3 = 82) -> Release inhibit
        #expect(!controller.evaluateClosedLoop(currentPercent: 82, targetLimit: 85, currentlyInhibited: true))
        #expect(!controller.evaluateClosedLoop(currentPercent: 80, targetLimit: 85, currentlyInhibited: true))

        // 3. In the deadband (83%, 84%) -> Keep previous state
        #expect(controller.evaluateClosedLoop(currentPercent: 84, targetLimit: 85, currentlyInhibited: true))
        #expect(!controller.evaluateClosedLoop(currentPercent: 84, targetLimit: 85, currentlyInhibited: false))
        #expect(controller.evaluateClosedLoop(currentPercent: 83, targetLimit: 85, currentlyInhibited: true))
        #expect(!controller.evaluateClosedLoop(currentPercent: 83, targetLimit: 85, currentlyInhibited: false))

        // 4. Target 100% -> Never inhibit
        #expect(!controller.evaluateClosedLoop(currentPercent: 100, targetLimit: 100, currentlyInhibited: true))
    }

    @Test("Charge Hold Lease Is Not Overridden by Closed Loop")
    func testChargeHoldLeaseOverridesClosedLoop() {
        // 高溫暫停租約有效時，無論電量遠低於上限或上限為 100%，閉迴路都不得恢復充電
        for (pct, limit) in [(40, 85), (79, 80), (50, 100), (99, 100)] {
            for closedLoop in [true, false] {
                let decision = ChargeSafetyPolicy.evaluate(
                    currentPercent: pct, chargeLimit: limit, closedLoopEnabled: closedLoop,
                    currentlyInhibited: false, holdActive: true, adapterDisabled: false
                )
                #expect(decision.inhibitCharging, "pct=\(pct) limit=\(limit) closedLoop=\(closedLoop)")
            }
        }

        // 租約解除後回到一般閉迴路判斷；BCLM 機型（非閉迴路）則解除抑制
        #expect(!ChargeSafetyPolicy.evaluate(
            currentPercent: 40, chargeLimit: 85, closedLoopEnabled: true,
            currentlyInhibited: true, holdActive: false, adapterDisabled: false
        ).inhibitCharging)
        #expect(ChargeSafetyPolicy.evaluate(
            currentPercent: 90, chargeLimit: 85, closedLoopEnabled: true,
            currentlyInhibited: false, holdActive: false, adapterDisabled: false
        ).inhibitCharging)
        #expect(!ChargeSafetyPolicy.evaluate(
            currentPercent: 90, chargeLimit: 85, closedLoopEnabled: false,
            currentlyInhibited: true, holdActive: false, adapterDisabled: false
        ).inhibitCharging)
    }

    @Test("Charge Intent Arbiter Priority")
    func testChargeIntentArbiterPriority() {
        let resolve = ChargeIntentArbiter.resolve

        // 只有使用者上限
        #expect(resolve(.init(userLimit: 80)) == .init(effectiveLimit: 80, pauseCharging: false, reason: .user))
        // 外出衝刺暫時覆寫為 100%，但不改變使用者上限本身
        #expect(resolve(.init(userLimit: 80, boostActive: true)).effectiveLimit == 100)
        // 高溫保護凌駕所有模式（含外出衝刺），並把上限壓到 80%
        let hot = resolve(.init(userLimit: 90, thermalPauseActive: true, dischargeActive: true, boostActive: true, sailingPaused: true, dockModeEngaged: true))
        #expect(hot == .init(effectiveLimit: 80, pauseCharging: true, reason: .thermal))
        #expect(resolve(.init(userLimit: 70, thermalPauseActive: true)).effectiveLimit == 70)
        // 主動放電優先於外出衝刺：目標回到使用者上限
        #expect(resolve(.init(userLimit: 80, dischargeActive: true, boostActive: true)) == .init(effectiveLimit: 80, pauseCharging: false, reason: .discharge))
        // 航行滑行 > 桌面底座
        #expect(resolve(.init(userLimit: 85, sailingPaused: true, sailingLowerBound: 70, dockModeEngaged: true)) == .init(effectiveLimit: 70, pauseCharging: false, reason: .sailing))
        // 桌面底座只在使用者上限高於 75% 時降低
        #expect(resolve(.init(userLimit: 90, dockModeEngaged: true)) == .init(effectiveLimit: 75, pauseCharging: false, reason: .dock))
        #expect(resolve(.init(userLimit: 70, dockModeEngaged: true)).reason == .user)
        // 上限一律夾在 50...100
        #expect(resolve(.init(userLimit: 10)).effectiveLimit == 50)
        #expect(resolve(.init(userLimit: 150)).effectiveLimit == 100)
        // 只有高溫保護會暫停充電
        for state in [ChargeModeState(userLimit: 80, boostActive: true), .init(userLimit: 80, sailingPaused: true), .init(userLimit: 80, dischargeActive: true)] {
            #expect(!resolve(state).pauseCharging)
        }
    }

    @Test("Sleep Overcharge Wake Check Scheduling")
    func testSleepWakeCheckDelay() {
        func delay(_ pct: Int?, limit: Int = 80, onAC: Bool = true, inhibited: Bool = false, closedLoop: Bool = true) -> TimeInterval? {
            ChargeSafetyPolicy.sleepWakeCheckDelay(currentPercent: pct, chargeLimit: limit, onAC: onAC, chargingInhibited: inhibited, closedLoopEnabled: closedLoop)
        }
        // 低於上限且正在充電 → 依最快 1.5%/分鐘估算抵達上限的時間（50→80% = 20 分鐘）
        #expect(abs((delay(50) ?? 0) - 20 * 60) < 0.001)
        // 距離上限很近 → 至少 3 分鐘；距離很遠 → 至多 60 分鐘後再檢查
        #expect(delay(79) == ChargeSafetyPolicy.sleepMinCheckInterval)
        #expect(delay(5, limit: 100 - 1) == ChargeSafetyPolicy.sleepMaxCheckInterval)
        // 不需要排程：已達上限、已暫停充電、未接電源、上限 100%、BCLM 硬體限充、電量讀取失敗
        #expect(delay(80) == nil)
        #expect(delay(50, inhibited: true) == nil)
        #expect(delay(50, onAC: false) == nil)
        #expect(delay(50, limit: 100) == nil)
        #expect(delay(50, closedLoop: false) == nil)
        #expect(delay(nil) == nil)
    }

    @Test("Charge Hold Lease Expiry")
    func testChargeHoldLeaseExpiry() {
        let now = Date()
        let lease = ChargeSafetyPolicy.defaultHoldLease
        #expect(ChargeSafetyPolicy.holdRenewInterval < lease)
        #expect(!ChargeSafetyPolicy.isHoldActive(expiresAt: nil, now: now))
        #expect(ChargeSafetyPolicy.isHoldActive(expiresAt: now.addingTimeInterval(lease), now: now))
        #expect(ChargeSafetyPolicy.isHoldActive(expiresAt: now.addingTimeInterval(1), now: now))
        // 已到期 → App 異常結束後自動復充
        #expect(!ChargeSafetyPolicy.isHoldActive(expiresAt: now, now: now))
        #expect(!ChargeSafetyPolicy.isHoldActive(expiresAt: now.addingTimeInterval(-5), now: now))
        // 到期時間異常遙遠（時鐘回撥 / 狀態檔損毀）→ 視為無效，避免永久停充
        #expect(!ChargeSafetyPolicy.isHoldActive(expiresAt: now.addingTimeInterval(lease * 10), now: now))
    }

    @Test("Discharge Safety Valve Releases Adapter Without App")
    func testDischargeSafetyValve() {
        func decide(_ pct: Int?, limit: Int = 80, closedLoop: Bool = true) -> ChargeSafetyPolicy.Decision {
            ChargeSafetyPolicy.evaluate(
                currentPercent: pct, chargeLimit: limit, closedLoopEnabled: closedLoop,
                currentlyInhibited: true, holdActive: false, adapterDisabled: true
            )
        }
        // 高於上限 → 持續放電，且放電期間維持既有抑制狀態
        #expect(decide(95) == .init(inhibitCharging: true, adapterDisabled: true))
        #expect(decide(81).adapterDisabled)
        // 降至上限 → 自動接回電源（Intel BCLM 機型同樣適用）
        #expect(!decide(80).adapterDisabled)
        #expect(!decide(80, closedLoop: false).adapterDisabled)
        #expect(!decide(30).adapterDisabled)
        // 電量讀取失敗 → 失效安全：接回電源並恢復充電
        #expect(decide(nil) == .init(inhibitCharging: false, adapterDisabled: false))
        // 上限異常（狀態檔損毀）時仍守住 20% 絕對下限
        #expect(decide(21, limit: 0).adapterDisabled)
        #expect(!decide(20, limit: 0).adapterDisabled)
        // 未放電時絕不主動停用電源轉接器
        #expect(!ChargeSafetyPolicy.evaluate(
            currentPercent: 100, chargeLimit: 80, closedLoopEnabled: true,
            currentlyInhibited: false, holdActive: false, adapterDisabled: false
        ).adapterDisabled)
    }

    @Test("Sleep Guardian Report Generation and Advice")
    func testSleepGuardianReportGeneration() {
        let wake = Date()
        let start = wake.addingTimeInterval(-7200) // 2 hours
        let report = SleepGuardian.buildReport(
            wakeTime: wake,
            sleepStartTime: start,
            startPercent: 85,
            endPercent: 84,
            wakeTemperature: 28.5,
            logAnalysis: nil
        )
        #expect(report.durationHours == 2.0)
        #expect(report.drainPercent == 1)
        #expect(report.isSafe)

        // Excessive temperature test
        let hotReport = SleepGuardian.buildReport(
            wakeTime: wake,
            sleepStartTime: start,
            startPercent: 85,
            endPercent: 83,
            wakeTemperature: 36.5,
            logAnalysis: nil
        )
        #expect(!hotReport.isSafe)
        #expect(hotReport.summary.contains("高"))
    }

    @Test("Battery Snapshot Computed Properties")
    func testBatterySnapshotComputedProperties() {
        var snap = BatterySnapshot()
        snap.percent = 80
        snap.charging = true
        snap.externalPower = true
        snap.voltage = 11400
        snap.current = 2500
        snap.fullCapacity = 5000
        snap.capacity = 4000
        snap.designCapacity = 5086
        snap.cycles = 120
        snap.cellVoltages = [3950, 3955, 3952]

        #expect(snap.cellImbalanceMv == 5)
        #expect(snap.cellSwellRisk?.level == .minimal)
        #expect(snap.healthPercent != nil)
        #expect(snap.estimatedRemainingYears != nil)
    }

    @Test("Session Comparator Comparison Logic")
    func testSessionComparatorComparisonLogic() {
        let d1 = Date()
        let d2 = d1.addingTimeInterval(3600)
        let sumA = LogSummary(
            path: "/tmp/a.csv", model: "MacBookPro16,2", macOS: "15.8.1",
            start: d1, end: d2, startPercent: 90, endPercent: 80,
            startCapacity: 4500, endCapacity: 4000, awakeWh: 12.5, sleepSeconds: 0
        )
        let sumB = LogSummary(
            path: "/tmp/b.csv", model: "MacBookPro16,2", macOS: "15.8.1",
            start: d1, end: d2, startPercent: 90, endPercent: 85,
            startCapacity: 4500, endCapacity: 4250, awakeWh: 6.2, sleepSeconds: 0
        )
        let text = SessionComparator.comparisonText(sumA, sumB)
        #expect(text.contains("MacBookPro16,2"))
        #expect(text.contains("電量下降"))
    }

    @Test("CSVSessionLogger Header and Column Integrity")
    func testCSVSessionLoggerHeaderIntegrity() {
        let header = CSVSessionLogger.csvHeader
        #expect(header.contains("timestamp"))
        #expect(header.contains("battery_percent"))
        #expect(header.contains("full_capacity_mAh"))
        #expect(header.contains("battery_power_W"))
    }
}
