import AppKit
import AppIntents
import ToggleryCore

/// The extension's side of the exchange with the app.
enum Link {
    private static var shared: ControlLink? {
        (Bundle.main.object(forInfoDictionaryKey: "ToggleryAppGroup") as? String).flatMap(ControlLink.init(group:))
    }

    static func switches(_ kind: ControlSwitch.Kind) -> [ControlSwitch] {
        (shared?.readStates() ?? []).filter { $0.kind == kind }
    }

    /// Returns once the app has done it: Control Center reads the state again right after.
    static func deliver(_ request: ControlRequest) async throws {
        guard try await shared?.deliver(request, launch: openAppIfNeeded) == true else { throw NoAnswer() }
    }

    private static func openAppIfNeeded() async {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: HelperInfo.appIdentifier).isEmpty else { return }
        // Togglery.app/Contents/PlugIns/ToggleryControls.appex
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    private struct NoAnswer: Error, CustomLocalizedStringResourceConvertible {
        let localizedStringResource: LocalizedStringResource = "Togglery did not respond. Open it, then try again."
    }
}
