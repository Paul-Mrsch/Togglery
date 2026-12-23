import Foundation
import Synchronization

/// Turns system sleep off for as long as someone needs it, and always turns it back on.
///
/// macOS remembers this setting across restarts. A marker file is therefore written before changing it: if the
/// helper stops for any reason, the next one finds the marker and restores normal sleep.
public final class SleepGuard: Sendable {
    public struct System: Sendable {
        let isSleepDisabled: @Sendable () -> Bool
        let setSleepDisabled: @Sendable (Bool) -> Bool

        public init(isSleepDisabled: @escaping @Sendable () -> Bool, setSleepDisabled: @escaping @Sendable (Bool) -> Bool) {
            self.isSleepDisabled = isSleepDisabled
            self.setSleepDisabled = setSleepDisabled
        }
    }

    private let marker: URL
    private let system: System
    private let holders = Mutex<Set<UUID>>([])

    public init(marker: URL, system: System) {
        self.marker = marker
        self.system = system
    }

    public var isHeld: Bool { holders.withLock { !$0.isEmpty } }

    /// Restores normal sleep after a crash or a restart. Returns false when it must be tried again.
    public func recover() -> Bool {
        holders.withLock { $0.isEmpty ? restore() : true }
    }

    public func acquire(_ holder: UUID) -> Bool {
        holders.withLock { holders in
            // Already off because of another tool: nothing to change, and nothing to restore later.
            if holders.isEmpty, !system.isSleepDisabled() {
                guard (try? Data().write(to: marker)) != nil else { return false }
                guard system.setSleepDisabled(true) else {
                    _ = restore()
                    return false
                }
            }
            holders.insert(holder)
            return true
        }
    }

    @discardableResult
    public func release(_ holder: UUID) -> Bool {
        holders.withLock { holders in
            guard holders.remove(holder) != nil, holders.isEmpty else { return true }
            return restore()
        }
    }

    private func restore() -> Bool {
        guard FileManager.default.fileExists(atPath: marker.path) else { return true }
        guard system.setSleepDisabled(false) else { return false }
        return (try? FileManager.default.removeItem(at: marker)) != nil
    }
}
