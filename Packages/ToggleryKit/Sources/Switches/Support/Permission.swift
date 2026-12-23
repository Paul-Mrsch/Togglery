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
        case .accessibility: L("Accessibility")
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

    var instructions: String {
        L("Allow Togglery in System Settings › Privacy & Security › %@, then try again.", title)
    }

    /// Never shows a prompt.
    @MainActor public var status: Status {
        switch self {
        case .accessibility: AXIsProcessTrusted() ? .granted : .notAsked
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

    /// Shows macOS's own prompt. For Bluetooth, waits for the answer.
    @MainActor public func request() async {
        switch self {
        case .accessibility:
            // The value of kAXTrustedCheckOptionPrompt, a global that Swift 6 considers unsafe.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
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
        case .accessibility: "Privacy_Accessibility"
        case .bluetooth: "Privacy_Bluetooth"
        case .automation: "Privacy_Automation"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}
