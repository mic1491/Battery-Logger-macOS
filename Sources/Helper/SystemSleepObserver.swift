import Foundation
import IOKit
import IOKit.pwr_mgt

/// 監聽系統睡眠 / 喚醒（IORegisterForSystemPower），於主執行緒 RunLoop 回呼
/// onWillSleep 會在允許系統入睡前同步執行完畢
final class SystemSleepObserver {
    // iokit_common_msg(...) 巨集未匯入 Swift，依 IOMessage.h 定義
    private static let canSystemSleep: natural_t = 0xE000_0270
    private static let systemWillSleep: natural_t = 0xE000_0280
    private static let systemHasPoweredOn: natural_t = 0xE000_0300

    private var rootPort: io_connect_t = 0
    private var notifyPort: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private let onWillSleep: () -> Void
    private let onDidWake: () -> Void

    init(onWillSleep: @escaping () -> Void, onDidWake: @escaping () -> Void) {
        self.onWillSleep = onWillSleep
        self.onDidWake = onDidWake

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        rootPort = IORegisterForSystemPower(refcon, &notifyPort, { refcon, _, messageType, messageArgument in
            guard let refcon else { return }
            let observer = Unmanaged<SystemSleepObserver>.fromOpaque(refcon).takeUnretainedValue()
            observer.handle(messageType: messageType, argument: messageArgument)
        }, &notifier)

        if rootPort != 0, let notifyPort {
            let source = IONotificationPortGetRunLoopSource(notifyPort).takeUnretainedValue()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func handle(messageType: natural_t, argument: UnsafeMutableRawPointer?) {
        switch messageType {
        case Self.canSystemSleep:
            IOAllowPowerChange(rootPort, Int(bitPattern: argument))
        case Self.systemWillSleep:
            onWillSleep()
            IOAllowPowerChange(rootPort, Int(bitPattern: argument))
        case Self.systemHasPoweredOn:
            onDidWake()
        default:
            break
        }
    }
}
