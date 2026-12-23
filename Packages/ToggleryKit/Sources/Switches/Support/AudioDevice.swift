import CoreAudio
import Foundation

struct AudioDevice {
    let id: AudioObjectID

    static var defaultInput: AudioDevice? {
        var address = address(kAudioHardwarePropertyDefaultInputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != kAudioObjectUnknown ? AudioDevice(id: id) : nil
    }

    static func onDefaultInputChange(_ handler: @escaping @MainActor () -> Void) {
        var address = address(kAudioHardwarePropertyDefaultInputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in
            MainActor.assumeIsolated { handler() }
        }
    }

    var name: String {
        var address = Self.address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return "" }
        return value?.takeRetainedValue() as String? ?? ""
    }

    // MARK: Input

    var canMute: Bool { isSettable(kAudioDevicePropertyMute) }

    var isMuted: Bool {
        var value: UInt32 = 0
        return read(kAudioDevicePropertyMute, into: &value) && value != 0
    }

    func setMuted(_ muted: Bool) {
        var value: UInt32 = muted ? 1 : 0
        write(kAudioDevicePropertyMute, &value)
    }

    /// Nil when macOS cannot change this device's volume.
    var volume: Float? {
        var value: Float32 = 0
        return isSettable(kAudioDevicePropertyVolumeScalar) && read(kAudioDevicePropertyVolumeScalar, into: &value) ? value : nil
    }

    func setVolume(_ volume: Float) {
        var value: Float32 = volume
        write(kAudioDevicePropertyVolumeScalar, &value)
    }

    // MARK: CoreAudio

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func isSettable(_ selector: AudioObjectPropertySelector) -> Bool {
        var address = Self.address(selector, scope: kAudioObjectPropertyScopeInput)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(id, &address)
            && AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }

    private func read<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, into value: inout T) -> Bool {
        var address = Self.address(selector, scope: kAudioObjectPropertyScopeInput)
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr
    }

    private func write<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ value: inout T) {
        var address = Self.address(selector, scope: kAudioObjectPropertyScopeInput)
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
