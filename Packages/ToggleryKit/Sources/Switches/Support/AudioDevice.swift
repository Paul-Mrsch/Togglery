import AudioToolbox
import CoreAudio
import Foundation

/// One side of an audio device: a headset has an output and an input, each with its own settings.
struct AudioDevice: Equatable {
    enum Direction {
        case input, output

        fileprivate var scope: AudioObjectPropertyScope {
            self == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        }
        fileprivate var defaultSelector: AudioObjectPropertySelector {
            self == .input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        }
    }

    let id: AudioObjectID
    let direction: Direction

    // MARK: Devices

    /// The devices offered in System Settings. Some apps add others that macOS does not let anyone choose.
    static func all(_ direction: Direction) -> [AudioDevice] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.map { AudioDevice(id: $0, direction: direction) }.filter(\.canBeDefault)
    }

    static func current(_ direction: Direction) -> AudioDevice? {
        let id: AudioObjectID? = read(system, address(direction.defaultSelector))
        return id.flatMap { $0 == kAudioObjectUnknown ? nil : AudioDevice(id: $0, direction: direction) }
    }

    func makeCurrent() -> Bool {
        Self.write(Self.system, Self.address(direction.defaultSelector), id)
    }

    private var canBeDefault: Bool {
        let value: UInt32? = Self.read(id, address(kAudioDevicePropertyDeviceCanBeDefaultDevice))
        return value == 1
    }

    var name: String { string(kAudioObjectPropertyName) ?? "" }
    /// Stays the same when the device is unplugged and plugged back in, unlike `id`.
    var uid: String { string(kAudioDevicePropertyDeviceUID) ?? "" }

    private func string(_ selector: AudioObjectPropertySelector) -> String? {
        var address = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    // MARK: Volume and mute

    var canMute: Bool { isSettable(kAudioDevicePropertyMute) }

    var isMuted: Bool {
        let value: UInt32? = Self.read(id, address(kAudioDevicePropertyMute))
        return value == 1
    }

    @discardableResult
    func setMuted(_ muted: Bool) -> Bool {
        Self.write(id, address(kAudioDevicePropertyMute), UInt32(muted ? 1 : 0))
    }

    /// The volume of all channels together. Many devices have no such setting of their own, so macOS computes it.
    private static let volumeSelector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume

    /// From 0 to 1. Nil when macOS cannot change this device's volume, as with most HDMI screens.
    var volume: Float? {
        guard isSettable(Self.volumeSelector) else { return nil }
        let value: Float32? = Self.read(id, address(Self.volumeSelector))
        return value
    }

    @discardableResult
    func setVolume(_ volume: Float) -> Bool {
        Self.write(id, address(Self.volumeSelector), Float32(min(1, max(0, volume))))
    }

    // MARK: CoreAudio

    fileprivate static let system = AudioObjectID(kAudioObjectSystemObject)

    fileprivate static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        Self.address(selector, direction.scope)
    }

    fileprivate var settingAddresses: [AudioObjectPropertyAddress] {
        [address(Self.volumeSelector), address(kAudioDevicePropertyMute)]
    }

    private func isSettable(_ selector: AudioObjectPropertySelector) -> Bool {
        var address = address(selector)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(id, &address)
            && AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }

    private static func read<T: BitwiseCopyable & ExpressibleByIntegerLiteral>(
        _ object: AudioObjectID, _ address: AudioObjectPropertyAddress
    ) -> T? {
        var address = address
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func write<T: BitwiseCopyable>(
        _ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T
    ) -> Bool {
        var address = address
        var value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }
}

/// Tells when a device is plugged in or removed, when the current one changes, and when its volume or mute changes.
@MainActor
final class AudioObserver {
    private let direction: AudioDevice.Direction
    private let handler: @MainActor () -> Void
    private var observed: AudioDevice?
    /// CoreAudio only removes a listener when given the very same block, so each one is kept.
    private var deviceBlock: AudioObjectPropertyListenerBlock?
    private var systemBlock: AudioObjectPropertyListenerBlock?

    init(_ direction: AudioDevice.Direction, handler: @escaping @MainActor () -> Void) {
        self.direction = direction
        self.handler = handler
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.followCurrentDevice()
                self?.handler()
            }
        }
        for selector in [kAudioHardwarePropertyDevices, direction.defaultSelector] {
            var address = AudioDevice.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioDevice.system, &address, .main, block)
        }
        systemBlock = block
        followCurrentDevice()
    }

    private func followCurrentDevice() {
        let current = AudioDevice.current(direction)
        guard current != observed else { return }
        if let observed, let deviceBlock {
            for var address in observed.settingAddresses {
                AudioObjectRemovePropertyListenerBlock(observed.id, &address, .main, deviceBlock)
            }
        }
        observed = current
        guard let current else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.handler() }
        }
        for var address in current.settingAddresses {
            AudioObjectAddPropertyListenerBlock(current.id, &address, .main, block)
        }
        deviceBlock = block
    }
}
