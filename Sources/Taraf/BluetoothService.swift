import Foundation
import IOBluetooth

/// Notices headphones (AirPods, Beats…) connecting and reads their battery levels.
final class BluetoothService: NSObject {
    var onDevice: ((NotchViewModel.Device) -> Void)?
    var onBatteryUpdate: ((NotchViewModel.Device) -> Void)?

    private var connectNote: IOBluetoothUserNotification?
    private let startedAt = Date()

    func start() {
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(connected(_:device:)))
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        // macOS reports already-connected devices when we register; skip those.
        guard Date().timeIntervalSince(startedAt) > 3 else {
            device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
            return
        }
        guard device.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) else { return }
        device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))

        let name = device.name ?? "Headphones"
        var info = NotchViewModel.Device(name: name, symbol: Self.symbol(for: name), connected: true)
        onDevice?(info)

        // Battery levels take a moment to show up after connecting.
        let address = Self.normalize(device.addressString ?? "")
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let levels = Self.batteryLevels(address: address, name: name) else { return }
            info.left = levels.left
            info.right = levels.right
            info.caseLevel = levels.case
            info.main = levels.main
            DispatchQueue.main.async { self?.onBatteryUpdate?(info) }
        }
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        note.unregister()
        guard device.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) else { return }
        let name = device.name ?? "Headphones"
        onDevice?(NotchViewModel.Device(name: name, symbol: Self.symbol(for: name), connected: false))
    }

    static func symbol(for name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") { return "beats.headphones" }
        return "headphones"
    }

    private static func normalize(_ address: String) -> String {
        address.uppercased().replacingOccurrences(of: "-", with: ":")
    }

    /// Reads battery levels the way System Information shows them.
    private static func batteryLevels(address: String, name: String) -> (left: Int?, right: Int?, case: Int?, main: Int?)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = json["SPBluetoothDataType"] as? [[String: Any]] else { return nil }

        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for (deviceName, value) in entry {
                    guard let d = value as? [String: Any] else { continue }
                    let addr = normalize(d["device_address"] as? String ?? "")
                    guard addr == address || deviceName == name else { continue }
                    func pct(_ key: String) -> Int? {
                        (d[key] as? String).flatMap { Int($0.replacingOccurrences(of: "%", with: "")) }
                    }
                    return (pct("device_batteryLevelLeft"), pct("device_batteryLevelRight"),
                            pct("device_batteryLevelCase"), pct("device_batteryLevelMain"))
                }
            }
        }
        return nil
    }
}
