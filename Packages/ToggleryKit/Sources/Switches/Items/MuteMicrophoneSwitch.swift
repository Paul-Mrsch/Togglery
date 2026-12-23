import CoreAudio
import Foundation
import ToggleryCore

final class MuteMicrophoneSwitch: SwitchItem {
    let id = SwitchID("muteMicrophone")
    var title: String { L("Mute Microphone") }
    let symbol = "mic.slash"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? { didSet { observeDefaultInput() } }

    private static let savedVolumeKey = "microphoneVolumeBeforeMute"
    private var isObserving = false

    func readState() async -> SwitchState {
        guard let device = AudioDevice.defaultInput else {
            return SwitchState(availability: .unsupported(L("No microphone found.")))
        }
        guard device.canMute || device.volume != nil else {
            return SwitchState(detail: device.name, availability: .unsupported(L("This microphone cannot be muted.")))
        }
        return SwitchState(isOn: isMuted(device), detail: device.name)
    }

    private func isMuted(_ device: AudioDevice) -> Bool {
        device.canMute ? device.isMuted : device.volume == 0
    }

    func apply(on: Bool) async throws {
        guard let device = AudioDevice.defaultInput else { throw SwitchError(L("No microphone found.")) }
        if device.canMute {
            device.setMuted(on)
        } else if on {
            // Without a mute control, lower the volume to zero and remember where it was.
            if let volume = device.volume, volume > 0 { UserDefaults.standard.set(volume, forKey: Self.savedVolumeKey) }
            device.setVolume(0)
        } else {
            let saved = UserDefaults.standard.float(forKey: Self.savedVolumeKey)
            device.setVolume(saved > 0 ? saved : 0.5)
        }
        for _ in 0..<10 where isMuted(device) != on { try await Task.sleep(for: .milliseconds(50)) }
        if isMuted(device) != on { throw SwitchError(L("%@ did not respond as expected.", device.name)) }
    }

    private func observeDefaultInput() {
        guard !isObserving, onChange != nil else { return }
        isObserving = true
        AudioDevice.onDefaultInputChange { [weak self] in self?.onChange?() }
    }
}
