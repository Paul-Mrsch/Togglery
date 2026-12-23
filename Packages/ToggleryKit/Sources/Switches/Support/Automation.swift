import AppKit
import Synchronization
import ToggleryCore

/// AppleScript, and the Automation permission that macOS asks for each target app.
enum Automation {
    static let finder = "com.apple.finder"
    static let systemEvents = "com.apple.systemevents"

    /// Whether scripts to this app run without a prompt. Never shows one. False when the app is not running.
    ///
    /// The system call can block forever, even when told not to ask. After a second it counts as "no", and
    /// no new call is made for that app until the blocked one returns.
    static func isAllowed(_ bundleID: String) async -> Bool {
        guard pendingChecks.withLock({ $0.insert(bundleID).inserted }) else { return false }
        let answer = OneShot()
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
                let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
                pendingChecks.withLock { _ = $0.remove(bundleID) }
                answer.once { continuation.resume(returning: status == noErr) }
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1) {
                answer.once { continuation.resume(returning: false) }
            }
        }
    }

    private static let pendingChecks = Mutex<Set<String>>([])

    /// Lets only the first of several callers through.
    private final class OneShot: Sendable {
        private let isDone = Mutex(false)
        func once(_ work: () -> Void) {
            let isFirst = isDone.withLock { done in
                defer { done = true }
                return !done
            }
            if isFirst { work() }
        }
    }

    /// May show macOS's permission prompt, so only call it after a user action, or once `isAllowed` is true.
    @discardableResult
    static func run(_ script: String, appName: String) async throws -> String {
        do {
            // Long enough for the user to answer the prompt.
            return try await Shell.run("/usr/bin/osascript", ["-e", script], timeout: 120)
        } catch let failure as Shell.Failure {
            if failure.message.contains("-1743") {
                throw SwitchError(L("Allow Togglery to control %@ in System Settings › Privacy & Security › Automation.", appName))
            }
            throw SwitchError(L("%@ did not respond as expected.", appName))
        }
    }
}
