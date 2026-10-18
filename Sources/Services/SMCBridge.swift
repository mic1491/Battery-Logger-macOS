import Foundation

@_silgen_name("BatteryLoggerReadCPUTemperature")
func BatteryLoggerReadCPUTemperature(_ value: UnsafeMutablePointer<Double>) -> Int32

@_silgen_name("BatteryLoggerReadChargeLimit")
func BatteryLoggerReadChargeLimit(_ value: UnsafeMutablePointer<Int32>) -> Int32

@_silgen_name("BatteryLoggerWriteChargeLimit")
func BatteryLoggerWriteChargeLimit(_ limit: Int32) -> Int32

@_silgen_name("BatteryLoggerSetChargingInhibited")
func BatteryLoggerSetChargingInhibited(_ inhibit: Int32) -> Int32

@_silgen_name("BatteryLoggerSetAdapterDisabled")
func BatteryLoggerSetAdapterDisabled(_ disabled: Int32) -> Int32
