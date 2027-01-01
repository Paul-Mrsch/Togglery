import AppKit
import CoreBluetooth
import ToggleryCore

/// What macOS makes the user allow before some switches can work.
public enum Permission: String, CaseIterable, Identifiable, Sendable {
    case accessibility, bluetooth, automation

    public enum Status: Sendable { case granted, notAsked, denied }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .accessibility: Self.hasOverridePage ? L("System & App Protection Override") : L("Accessibility")
        case .bluetooth: L("Bluetooth")
        case .automation: L("Automation")
        }
    }

    public var reason: String {
        switch self {
        case .accessibility: L("To lock the keyboard.")
        case .bluetooth: L("To connect your headphones.")
        case .automation: L("For the Trash, the Dock and music. macOS asks for each app, the first time you use the switch.")
        }
    }

    public var symbol: String {
        switch self {
        case .accessibility: "accessibility"
        case .bluetooth: "headphones"
        case .automation: "gearshape.2"
        }
    }

    /// What to do in System Settings, when its page does not make it obvious.
    public var steps: String? {
        guard self == .accessibility, Self.hasOverridePage else { return nil }
        return L("In System Settings › Privacy & Security › System & App Protection Override, click +, choose Togglery, then “Override System Protections”.")
    }

    /// macOS 27.3 moved this access out of the Accessibility page, now kept for assistive apps.
    static var hasOverridePage: Bool { if #available(macOS 27.3, *) { true } else { false } }

    var instructions: String {
        steps ?? L("Allow Togglery in System Settings › Privacy & Security › %@, then try again.", title)
    }

    /// Never shows a prompt.
    @MainActor public var status: Status {
        switch self {
        case .accessibility: AccessibilityAccess.isGranted ? .granted : .notAsked
        case .bluetooth:
            switch CBManager.authorization {
            case .allowedAlways: .granted
            case .notDetermined: .notAsked
            default: .denied
            }
        // Differs for each controlled app: only System Settings shows the whole picture.
        case .automation: .notAsked
        }
    }

    private static let askedKey = "accessibilityAsked"

    /// Shows macOS's own prompt. For Bluetooth, waits for the answer.
    @MainActor public func request() async {
        switch self {
        case .accessibility:
            AccessibilityAccess.showPrompt()
            // Since macOS 27.3, the prompt does not come back once refused: the button would do nothing.
            if Self.hasOverridePage, UserDefaults.standard.bool(forKey: Self.askedKey) { openSettings() }
            UserDefaults.standard.set(true, forKey: Self.askedKey)
        case .bluetooth:
            guard CBManager.authorization == .notDetermined else { return openSettings() }
            let manager = CBCentralManager(delegate: nil, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
            for _ in 0..<300 where CBManager.authorization == .notDetermined { try? await Task.sleep(for: .milliseconds(200)) }
            withExtendedLifetime(manager) {}
        case .automation: openSettings()
        }
    }

    @MainActor public func openSettings() {
        let pane = switch self {
        // Also opens the new page of macOS 27.3.
        case .accessibility: "Privacy_Accessibility"
        case .bluetooth: "Privacy_Bluetooth"
        case .automation: "Privacy_Automation"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}
