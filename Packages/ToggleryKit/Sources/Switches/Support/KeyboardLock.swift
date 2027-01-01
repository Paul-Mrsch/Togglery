import AppKit
import CoreGraphics

/// Swallows every key press. The mouse keeps working, and macOS lifts the lock by itself if the app stops.
/// The power button and Touch ID cannot be blocked.
@MainActor
final class KeyboardLock {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isActive: Bool { tap != nil }

    /// Returns false without `Permission.accessibility`.
    func start() -> Bool {
        guard tap == nil else { return true }
        // 14 is NX_SYSDEFINED: brightness, volume and media keys.
        let types: [UInt32] = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue, 14]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1)) }
        guard AccessibilityAccess.isGranted, let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                // macOS turns off a tap that it finds too slow: turn it back on.
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let context {
                        let lock = Unmanaged<KeyboardLock>.fromOpaque(context).takeUnretainedValue()
                        MainActor.assumeIsolated { lock.resume() }
                    }
                    return Unmanaged.passUnretained(event)
                }
                // System events also carry mouse buttons (subtype 7), which must go through.
                if type.rawValue == 14, NSEvent(cgEvent: event)?.subtype.rawValue != 8 { return Unmanaged.passUnretained(event) }
                return nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
    }

    private func resume() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}
