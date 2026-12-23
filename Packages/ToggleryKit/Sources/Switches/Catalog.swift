import ToggleryCore

@MainActor
public enum Catalog {
    public static func makeItems() -> [any SwitchItem] {
        [
            DesktopIconsSwitch(), DarkModeSwitch(), KeepAwakeSwitch(), ScreenSaverSwitch(), HeadphonesSwitch(),
            DoNotDisturbSwitch(), NightShiftSwitch(), TrueToneSwitch(), PlayMusicSwitch(),
            MuteSwitch(.output), AudioDeviceSwitch(.output), MuteSwitch(.input), AudioDeviceSwitch(.input),
            ScreenCleanSwitch(), LockKeyboardSwitch(), LockScreenSwitch(), DisplaySleepSwitch(), ScreenResolutionSwitch(),
            HideWindowsSwitch(), HideDockSwitch(), WidgetsSwitch(), StageManagerSwitch(), HiddenFilesSwitch(),
            EjectDisksSwitch(), EmptyPasteboardSwitch(), EmptyTrashSwitch(), XcodeCacheSwitch(), LowPowerSwitch(),
            EnergyModeSwitch(),
        ]
    }

    /// Shown the first time the app opens.
    public static let defaultVisible = [
        "desktopIcons", "darkMode", "keepAwake", "screenSaver", "headphones", "doNotDisturb", "nightShift", "trueTone", "muteSound", "audioOutput",
        "screenClean",
    ].map { SwitchID($0) }
}
