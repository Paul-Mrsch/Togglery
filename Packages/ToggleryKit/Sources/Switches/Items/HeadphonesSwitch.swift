import CoreBluetooth
import Foundation
import IOBluetooth
import ToggleryCore

final class HeadphonesSwitch: SwitchItem {
    let id = SwitchID("headphones")
    var title: String { L("Connect Headphones") }
    let symbol = "headphones"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    private static let chosenKey = "headphonesAddress"
    private var observer: ConnectionObserver?

    func readState() async -> SwitchState {
        switch CBManager.authorization {
        case .allowedAlways: break
        // Listing the devices now would show macOS's prompt.
        case .notDetermined: return SwitchState(detail: L("Click to allow Bluetooth"))
        default: return SwitchState(availability: .unsupported(Permission.bluetooth.instructions))
        }
        observe()
        let devices = Self.devices
        guard let device = chosen(in: devices) else { return SwitchState(detail: L("No paired headphones")) }
        let isOn = device.isConnected()
        return SwitchState(
            isOn: isOn, detail: [device.name, isOn ? Self.battery(device) : nil].compactMap(\.self).joined(separator: " · "),
            options: devices.count < 2 ? [] : devices.map {
                SwitchOption(id: $0.addressString, title: $0.name ?? $0.addressString, isSelected: $0.addressString == device.addressString)
            }
        )
    }

    func select(option: String) async throws { UserDefaults.standard.set(option, forKey: Self.chosenKey) }

    func apply(on: Bool) async throws {
        if CBManager.authorization == .notDetermined { await Permission.bluetooth.request() }
        guard CBManager.authorization == .allowedAlways else { throw SwitchError(Permission.bluetooth.instructions) }
        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else {
            throw SwitchError(L("Turn on Bluetooth first."))
        }
        guard let device = chosen(in: Self.devices), let address = device.addressString else {
            throw SwitchError(L("No paired headphones"))
        }
        guard device.isConnected() != on else { return }
        // Connecting blocks for several seconds when the headphones are out of reach.
        let succeeded = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let device = IOBluetoothDevice(addressString: address)
                let result = on ? device?.openConnection() : device?.closeConnection()
                continuation.resume(returning: result == kIOReturnSuccess)
            }
        }
        guard succeeded else { throw SwitchError(L("%@ did not respond as expected.", device.name ?? address)) }
        for _ in 0..<20 where device.isConnected() != on { try await Task.sleep(for: .milliseconds(100)) }
    }

    // MARK: Devices

    private static var devices: [IOBluetoothDevice] {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.filter { $0.deviceClassMajor == kBluetoothDeviceClassMajorAudio && $0.addressString != nil }
    }

    /// The user's choice, otherwise the connected device, otherwise the first one.
    private func chosen(in devices: [IOBluetoothDevice]) -> IOBluetoothDevice? {
        let saved = UserDefaults.standard.string(forKey: Self.chosenKey)
        return devices.first { $0.addressString == saved } ?? devices.first { $0.isConnected() } ?? devices.first
    }

    /// Undocumented: missing or zero when macOS does not know the level.
    private static func battery(_ device: IOBluetoothDevice) -> String? {
        func level(_ key: String) -> Int? {
            guard device.responds(to: NSSelectorFromString(key)), let value = device.value(forKey: key) as? Int else { return nil }
            return (1...100).contains(value) ? value : nil
        }
        return batteryText(left: level("batteryPercentLeft"), right: level("batteryPercentRight"), single: level("batteryPercentSingle"))
    }

    static func batteryText(left: Int?, right: Int?, single: Int?) -> String? {
        switch (left, right) {
        case let (left?, right?): L("L %d%%, R %d%%", left, right)
        case let (level?, nil), let (nil, level?): "\(level) %"
        default: single.map { "\($0) %" }
        }
    }

    private func observe() {
        guard observer == nil, onChange != nil, CBManager.authorization == .allowedAlways else { return }
        observer = ConnectionObserver { [weak self] in self?.onChange?() }
    }
}

/// Tells when a Bluetooth device connects or disconnects, whoever asked for it.
/// Not bound to the main thread: macOS calls the two methods below on a queue of its own, and Swift would stop the app.
final class ConnectionObserver: NSObject {
    private let handler: @MainActor () -> Void
    private var notification: IOBluetoothUserNotification?

    /// Tests do not register: they call the methods below as macOS does.
    init(registers: Bool = true, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init()
        guard registers else { return }
        notification = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected))
    }

    @objc private func connected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(disconnected))
        tell()
    }

    @objc private func disconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        tell()
    }

    private func tell() {
        let handler = handler
        Task { @MainActor in handler() }
    }
}
