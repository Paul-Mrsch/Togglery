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
