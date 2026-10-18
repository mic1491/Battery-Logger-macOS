import Foundation

/// 一維擴展卡爾曼濾波器（平滑 SOH 健康度讀值，濾除瞬時溫度與電壓波動雜訊）
public struct KalmanSOHFilter: Sendable {
    public private(set) var filteredSOHPercent: Double
    public private(set) var rawSOHPercent: Double
    public private(set) var estimationErrorCovariance: Double

    public let processNoiseQ: Double
    public let measurementNoiseR: Double

    public init(
        initialSOH: Double = 100.0,
        initialCovariance: Double = 1.0,
        processNoiseQ: Double = 0.0001,
        measurementNoiseR: Double = 0.45
    ) {
        self.filteredSOHPercent = initialSOH
        self.rawSOHPercent = initialSOH
        self.estimationErrorCovariance = initialCovariance
        self.processNoiseQ = processNoiseQ
        self.measurementNoiseR = measurementNoiseR
    }

    @discardableResult
    public mutating func update(rawSOH: Double, temperatureC: Double = 25.0) -> Double {
        guard rawSOH > 0 else { return filteredSOHPercent }
        rawSOHPercent = rawSOH

        let priorEstimate = filteredSOHPercent
        let priorErrorCovariance = estimationErrorCovariance + processNoiseQ

        let tempDiff = abs(temperatureC - 25.0)
        let dynamicR = measurementNoiseR * (1.0 + (tempDiff / 10.0))

        let kalmanGain = priorErrorCovariance / (priorErrorCovariance + dynamicR)
        filteredSOHPercent = priorEstimate + kalmanGain * (rawSOH - priorEstimate)
        estimationErrorCovariance = (1.0 - kalmanGain) * priorErrorCovariance
        return filteredSOHPercent
    }
}
