import Foundation
import IOKit.ps

/// IOKit 電源狀態變更事件驅動監聽器（整合 IOPSNotificationCreateRunLoopSource 與兜底 Timer）
public final class PowerSourceObserver {
    private var iopsRunLoopSource: CFRunLoopSource?
    private var fallbackTimer: Timer?
    private let onPowerStateChange: @Sendable () -> Void

    public init(fallbackInterval: TimeInterval = 30.0, onChange: @escaping @Sendable () -> Void) {
        self.onPowerStateChange = onChange
        start(fallbackInterval: fallbackInterval)
    }

    public func start(fallbackInterval: TimeInterval = 30.0) {
        stopFallbackTimer()
        let callback = onPowerStateChange
        let timer = Timer(timeInterval: fallbackInterval, repeats: true) { _ in
            callback()
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        self.fallbackTimer = timer

        if iopsRunLoopSource == nil {
            let source = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let observer = Unmanaged<PowerSourceObserver>.fromOpaque(context).takeUnretainedValue()
                observer.onPowerStateChange()
            }, Unmanaged.passUnretained(self).toOpaque())

            if let retained = source?.takeRetainedValue() {
                CFRunLoopAddSource(CFRunLoopGetMain(), retained, .commonModes)
                self.iopsRunLoopSource = retained
            }
        }
    }

    public func pauseForSleep() {
        stopFallbackTimer()
    }

    public func resumeFromSleep(fallbackInterval: TimeInterval = 30.0) {
        stopFallbackTimer()
        let callback = onPowerStateChange
        let timer = Timer(timeInterval: fallbackInterval, repeats: true) { _ in
            callback()
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        self.fallbackTimer = timer
    }

    private func stopFallbackTimer() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    deinit {
        stopFallbackTimer()
        if let iopsRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), iopsRunLoopSource, .commonModes)
        }
    }
}
