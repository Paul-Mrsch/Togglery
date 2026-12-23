import ToggleryCore

@MainActor
public enum Catalog {
    public static func makeItems() -> [any SwitchItem] {
        [
            DesktopIconsSwitch(), DarkModeSwitch(), KeepAwakeSwitch(), ScreenSaverSwitch(), HeadphonesSwitch(),
            DoNotDisturbSwitch(), NightShiftSwitch(), TrueToneSwitch(), MuteMicrophoneSwitch(), PlayMusicSwitch(),
            ScreenCleanSwitch(), LockKeyboardSwitch(), LockScreenSwitch(), DisplaySleepSwitch(), ScreenResolutionSwitch(),
            HideWindowsSwitch(), HideDockSwitch(), WidgetsSwitch(), StageManagerSwitch(), HiddenFilesSwitch(),
            EjectDisksSwitch(), EmptyPasteboardSwitch(), EmptyTrashSwitch(), XcodeCacheSwitch(), LowPowerSwitch(),
            EnergyModeSwitch(),
        ]
    }

    /// Shown the first time the app opens.
    public static let defaultVisible = [
        "desktopIcons", "darkMode", "keepAwake", "screenSaver", "headphones", "doNotDisturb", "nightShift", "trueTone", "screenClean",
    ].map { SwitchID($0) }
}
