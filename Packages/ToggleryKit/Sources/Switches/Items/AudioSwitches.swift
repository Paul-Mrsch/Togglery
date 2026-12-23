import Foundation
import ToggleryCore

/// Mutes the current output or input, and sets its volume.
final class MuteSwitch: SwitchItem {
    let id: SwitchID
    let kind = SwitchKind.toggle
    var levelTitle: String? { L("Volume") }
    var title: String { direction == .output ? L("Mute Sound") : L("Mute Microphone") }
    var symbol: String { direction == .output ? "speaker.slash" : "mic.slash" }
    var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    private let direction: AudioDevice.Direction
    private let defaults: UserDefaults
    private var observer: AudioObserver?

    init(_ direction: AudioDevice.Direction, defaults: UserDefaults = .standard) {
        self.direction = direction
        self.defaults = defaults
        id = SwitchID(direction == .output ? "muteSound" : "muteMicrophone")
    }

    private var missingDevice: String { direction == .output ? L("No audio output found.") : L("No microphone found.") }
    private var savedVolumeKey: String { "volumeBeforeMute.\(id.rawValue)" }

    func readState() async -> SwitchState {
        guard let device = AudioDevice.current(direction) else {
            return SwitchState(availability: .unsupported(missingDevice))
        }
        let volume = device.volume
        guard device.canMute || volume != nil else {
            return SwitchState(availability: .unsupported(L("%@ has its own volume control.", device.name)))
        }
        let detail = [device.name, volume.map { Double($0).formatted(.percent.precision(.fractionLength(0))) }]
        return SwitchState(
            isOn: isMuted(device), detail: detail.compactMap(\.self).joined(separator: " · "), level: volume.map(Double.init),
            isLevelIdle: isMuted(device)
        )
    }

    private func isMuted(_ device: AudioDevice) -> Bool {
        device.canMute ? device.isMuted : device.volume == 0
    }

    func apply(on: Bool) async throws {
        guard let device = AudioDevice.current(direction) else { throw SwitchError(missingDevice) }
        if device.canMute {
            device.setMuted(on)
        } else if on {
            // Without a mute control, lower the volume to zero and remember where it was.
            if let volume = device.volume, volume > 0 { defaults.set(volume, forKey: savedVolumeKey) }
            device.setVolume(0)
        } else {
            let saved = defaults.float(forKey: savedVolumeKey)
            device.setVolume(saved > 0 ? saved : 0.5)
        }
        for _ in 0..<10 where isMuted(device) != on { try await Task.sleep(for: .milliseconds(50)) }
        if isMuted(device) != on { throw SwitchError(L("%@ did not respond as expected.", device.name)) }
    }

    func setLevel(_ level: Double) async throws {
        guard let device = AudioDevice.current(direction) else { throw SwitchError(missingDevice) }
        guard device.setVolume(Float(level)) else { throw SwitchError(L("%@ did not respond as expected.", device.name)) }
        // Like the volume keys: moving the slider brings the sound back.
        if level > 0, device.canMute, device.isMuted { device.setMuted(false) }
    }

    private func observe() {
        guard observer == nil, onChange != nil else { return }
        observer = AudioObserver(direction) { [weak self] in self?.onChange?() }
    }
}

/// Chooses the current output or input.
final class AudioDeviceSwitch: SwitchItem {
    let id: SwitchID
    let kind = SwitchKind.picker
    var title: String { direction == .output ? L("Sound Output") : L("Sound Input") }
    var symbol: String { direction == .output ? "hifispeaker" : "mic" }
    var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    private let direction: AudioDevice.Direction
    private var observer: AudioObserver?

    init(_ direction: AudioDevice.Direction) {
        self.direction = direction
        id = SwitchID(direction == .output ? "audioOutput" : "audioInput")
    }

    func readState() async -> SwitchState {
        let devices = AudioDevice.all(direction), current = AudioDevice.current(direction)
        guard !devices.isEmpty else {
            return SwitchState(availability: .unsupported(direction == .output ? L("No audio output found.") : L("No microphone found.")))
        }
        return SwitchState(
            detail: current?.name,
            options: devices.map { SwitchOption(id: $0.uid, title: $0.name, isSelected: $0 == current) }
        )
    }

    func apply(on: Bool) async throws {}

    func select(option: String) async throws {
        guard let device = AudioDevice.all(direction).first(where: { $0.uid == option }) else {
            throw SwitchError(L("This device is no longer connected."))
        }
        guard device.makeCurrent() else { throw SwitchError(L("macOS refused to change this setting.")) }
        for _ in 0..<20 where AudioDevice.current(direction) != device { try await Task.sleep(for: .milliseconds(50)) }
        if AudioDevice.current(direction) != device { throw SwitchError(L("%@ did not respond as expected.", device.name)) }
    }

    private func observe() {
        guard observer == nil, onChange != nil else { return }
        observer = AudioObserver(direction) { [weak self] in self?.onChange?() }
    }
}
