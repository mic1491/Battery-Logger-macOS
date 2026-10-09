import SwiftUI
import AppKit
import Foundation
import IOBluetooth
import IOKit

public struct PairedPeripheralDevice: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let address: String
    public let isConnected: Bool
    public let batteryPercent: Int?
    public let iconName: String
    public let deviceType: String
    public let lastUpdated: Date

    public init(
        id: String,
        name: String,
        address: String,
        isConnected: Bool,
        batteryPercent: Int?,
        iconName: String,
        deviceType: String,
        lastUpdated: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.isConnected = isConnected
        self.batteryPercent = batteryPercent
        self.iconName = iconName
        self.deviceType = deviceType
        self.lastUpdated = lastUpdated
    }
}

@MainActor
public final class PeripheralBatteryMonitor: ObservableObject {
    public static let shared = PeripheralBatteryMonitor()

    @Published public var peripherals: [PairedPeripheralDevice] = []
    @Published public var isScanning: Bool = false

    public init() {
        refreshPeripherals()
    }

    public func refreshPeripherals() {
        isScanning = true
        Task.detached(priority: .userInitiated) {
            let hidBatteries = Self.fetchHIDBatteries()
            let btDevices = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []

            var results: [PairedPeripheralDevice] = []

            for dev in btDevices {
                let name = dev.nameOrAddress ?? "未知藍牙裝置"
                let address = dev.addressString ?? UUID().uuidString
                let connected = dev.isConnected()
                let cleanAddr = address.replacingOccurrences(of: "-", with: ":").lowercased()

                var pct = hidBatteries[cleanAddr]
                if pct == nil {
                    // Try name match
                    pct = hidBatteries[name.lowercased()]
                }

                let (icon, type) = Self.categorizeDevice(name: name)

                results.append(PairedPeripheralDevice(
                    id: address,
                    name: name,
                    address: address,
                    isConnected: connected,
                    batteryPercent: pct,
                    iconName: icon,
                    deviceType: type
                ))
            }

            // Also include HID devices that might not be in standard Bluetooth pairing (e.g. 2.4G dongles, Magic Accessories)
            for (key, val) in hidBatteries where !results.contains(where: { $0.name.lowercased() == key || $0.address.lowercased() == key }) {
                let (icon, type) = Self.categorizeDevice(name: key)
                results.append(PairedPeripheralDevice(
                    id: key,
                    name: key.capitalized,
                    address: key,
                    isConnected: true,
                    batteryPercent: val,
                    iconName: icon,
                    deviceType: type
                ))
            }

            // Sort: Connected first, then with battery percent, then by name
            results.sort {
                if $0.isConnected != $1.isConnected { return $0.isConnected && !$1.isConnected }
                if ($0.batteryPercent != nil) != ($1.batteryPercent != nil) { return $0.batteryPercent != nil }
                return $0.name < $1.name
            }

            let finalResults = results
            await MainActor.run {
                self.peripherals = finalResults
                self.isScanning = false
            }
        }
    }

    nonisolated private static func fetchHIDBatteries() -> [String: Int] {
        var map: [String: Int] = [:]
        let matching = IOServiceMatching("AppleDeviceManagementHIDEventService")
        guard let matching else { return map }

        var iterator: io_iterator_t = IO_OBJECT_NULL
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else { return map }

        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }

            let productRef = IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0)
            let batteryRef = IORegistryEntryCreateCFProperty(service, "BatteryPercent" as CFString, kCFAllocatorDefault, 0)
            let addressRef = IORegistryEntryCreateCFProperty(service, "DeviceAddress" as CFString, kCFAllocatorDefault, 0)

            var pctVal: Int?
            if let batteryNum = batteryRef?.takeRetainedValue() as? NSNumber {
                pctVal = batteryNum.intValue
            }

            if let pct = pctVal {
                if let addr = addressRef?.takeRetainedValue() as? String {
                    map[addr.lowercased()] = pct
                }
                if let prod = productRef?.takeRetainedValue() as? String {
                    map[prod.lowercased()] = pct
                }
            }
        }
        IOObjectRelease(iterator)
        return map
    }

    nonisolated private static func categorizeDevice(name: String) -> (icon: String, type: String) {
        let n = name.lowercased()
        if n.contains("airpods pro") {
            return ("airpodspro", "AirPods Pro")
        } else if n.contains("airpods max") {
            return ("airpodsmax", "AirPods Max")
        } else if n.contains("airpods") {
            return ("airpods", "AirPods")
        } else if n.contains("watch") {
            return ("applewatch", "Apple Watch")
        } else if n.contains("iphone") {
            return ("iphone", "iPhone")
        } else if n.contains("ipad") {
            return ("ipad", "iPad")
        } else if n.contains("mouse") {
            return ("magicmouse", "巧控滑鼠")
        } else if n.contains("keyboard") {
            return ("keyboard", "巧控鍵盤")
        } else if n.contains("trackpad") {
            return ("computermouse", "巧控板")
        } else if n.contains("mac") {
            return ("desktopcomputer", "Mac 電腦")
        } else if n.contains("headphone") || n.contains("beats") || n.contains("wh-") {
            return ("headphones", "無線耳機")
        } else {
            return ("wave.3.forward.circle.fill", "藍牙外設")
        }
    }
}
