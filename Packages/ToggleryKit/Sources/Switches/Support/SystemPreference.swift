import Foundation

/// A yes/no setting that belongs to another app or to macOS.
struct SystemPreference: Sendable {
    let key: String
    let domain: String

    func read(default fallback: Bool = false) -> Bool {
        CFPreferencesAppSynchronize(domain as CFString)
        return (CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? NSNumber)?.boolValue ?? fallback
    }

    @discardableResult
    func write(_ value: Bool) -> Bool {
        CFPreferencesSetAppValue(key as CFString, value as CFBoolean, domain as CFString)
        return CFPreferencesAppSynchronize(domain as CFString)
    }
}

/// Tells when settings change, whoever changes them.
final class PreferenceObserver: NSObject {
    private let defaults: UserDefaults?
    private let keys: [String]
    private let handler: @MainActor @Sendable () -> Void

    init(domain: String, keys: [String], handler: @escaping @MainActor @Sendable () -> Void) {
        defaults = UserDefaults(suiteName: domain)
        self.keys = keys
        self.handler = handler
        super.init()
        for key in keys { defaults?.addObserver(self, forKeyPath: key, context: nil) }
    }

    deinit {
        for key in keys { defaults?.removeObserver(self, forKeyPath: key) }
    }

    /// Called on any thread.
    override func observeValue(
        forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {
        let handler = handler
        Task { @MainActor in handler() }
    }
}
