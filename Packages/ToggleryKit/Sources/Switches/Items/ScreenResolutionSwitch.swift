import AppKit
import CoreGraphics
import ToggleryCore

final class ScreenResolutionSwitch: SwitchItem {
    let id = SwitchID("screenResolution")
    var title: String { L("Screen Resolution") }
    let symbol = "aspectratio"
    let kind = SwitchKind.picker
    var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    private static let lowResolutionOption = "lowResolution"
    private var observer: (any NSObjectProtocol)?

    private var showsLowResolution: Bool {
        get { UserDefaults.standard.bool(forKey: "showsLowResolutionModes") }
        set { UserDefaults.standard.set(newValue, forKey: "showsLowResolutionModes") }
    }

    func readState() async -> SwitchState {
        let screens = NSScreen.screens.compactMap(Screen.init)
        let options = screens.flatMap { screen in
            DisplayMode.choices(from: screen.modes, current: screen.current, onlyHiDPI: !showsLowResolution).map { mode in
                SwitchOption(
                    id: "\(screen.id):\(mode.id)", title: Self.title(mode), isSelected: mode == screen.current, section: screen.name
                )
            }
        }
        return SwitchState(
            detail: screens.first?.current.map(Self.title),
            options: options + [SwitchOption(
                id: Self.lowResolutionOption, title: L("Show low resolution modes"), isSelected: showsLowResolution, section: ""
            )]
        )
    }

    func apply(on: Bool) async throws {}

    func select(option: String) async throws {
        if option == Self.lowResolutionOption { return showsLowResolution.toggle() }
        let parts = option.split(separator: ":")
        guard parts.count == 2, let display = CGDirectDisplayID(parts[0]), let modeID = Int32(parts[1]),
              let previous = CGDisplayCopyDisplayMode(display), previous.ioDisplayModeID != modeID,
              let mode = Screen.allModes(display).first(where: { $0.ioDisplayModeID == modeID }) else { return }
        // Until the user confirms, the change ends with the session, so a restart is always a way out.
        try Self.set(mode, on: display, .forSession)
        if await KeepChangePrompt.ask(L("Keep this resolution?")) {
            try Self.set(mode, on: display, .permanently)
        } else {
            try Self.set(previous, on: display, .permanently)
        }
    }

    private static func set(_ mode: CGDisplayMode, on display: CGDirectDisplayID, _ option: CGConfigureOption) throws {
        var configuration: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configuration) == .success else { throw SwitchError(L("macOS refused to change this setting.")) }
        guard CGConfigureDisplayWithDisplayMode(configuration, display, mode, nil) == .success else {
            CGCancelDisplayConfiguration(configuration)
            throw SwitchError(L("macOS refused to change this setting."))
        }
        guard CGCompleteDisplayConfiguration(configuration, option) == .success else {
            throw SwitchError(L("macOS refused to change this setting."))
        }
    }

    static func title(_ mode: DisplayMode) -> String { "\(mode.width) × \(mode.height)" }

    private func observe() {
        guard observer == nil, onChange != nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
    }

    @MainActor
    private struct Screen {
        let id: CGDirectDisplayID
        let name: String
        let modes: [DisplayMode]
        let current: DisplayMode?

        init?(_ screen: NSScreen) {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            id = number.uint32Value
            name = screen.localizedName
            modes = Self.allModes(id).map(Self.convert)
            current = CGDisplayCopyDisplayMode(id).map(Self.convert)
        }

        static func allModes(_ display: CGDirectDisplayID) -> [CGDisplayMode] {
            let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
            let modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
            return modes.filter { $0.isUsableForDesktopGUI() }
        }

        private static func convert(_ mode: CGDisplayMode) -> DisplayMode {
            DisplayMode(
                id: mode.ioDisplayModeID, width: mode.width, height: mode.height,
                pixelWidth: mode.pixelWidth, refreshRate: mode.refreshRate
            )
        }
    }
}
