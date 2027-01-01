import ApplicationServices

/// The access that locking the keyboard needs: control of the whole Mac, not of chosen apps only.
/// Since macOS 27.3 the user can allow a few apps, for which `AXIsProcessTrusted` already answers yes.
enum AccessibilityAccess {
    /// Never shows a prompt.
    static var isGranted: Bool { isTrusted(prompt: false) }

    /// macOS may show nothing, for example when the user refused recently.
    static func showPrompt() { _ = isTrusted(prompt: true) }

    private static func isTrusted(prompt: Bool) -> Bool {
        // The value of kAXTrustedCheckOptionPrompt, a global that Swift 6 considers unsafe.
        var options: [String: Any] = ["AXTrustedCheckOptionPrompt": prompt]
        if let target = constant("kAXTrustedCheckOptionTargetBundleIdentifier"), let all = constant("kAXTrustedCheckTargetAllApplications") {
            options[target] = all
        }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// Looked up while running: new in macOS 27.3, and unknown to the older SDK that builds may use.
    static func constant(_ name: String) -> String? {
        // RTLD_DEFAULT: everything the app has loaded.
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return address.assumingMemoryBound(to: CFString?.self).pointee as String?
    }
}
