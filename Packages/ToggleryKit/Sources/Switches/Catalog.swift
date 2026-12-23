import ToggleryCore

@MainActor
public enum Catalog {
    public static func makeItems() -> [any SwitchItem] {
        [
            DesktopIconsSwitch(), KeepAwakeSwitch(), ScreenSaverSwitch(), DisplaySleepSwitch(),
            MuteMicrophoneSwitch(), PlayMusicSwitch(), HideWindowsSwitch(), HideDockSwitch(),
            WidgetsSwitch(), StageManagerSwitch(), HiddenFilesSwitch(), EjectDisksSwitch(),
            EmptyPasteboardSwitch(), EmptyTrashSwitch(), XcodeCacheSwitch(), LowPowerSwitch(),
        ]
    }

    /// Shown the first time the app opens.
    public static let defaultVisible = [
        "desktopIcons", "keepAwake", "screenSaver", "muteMicrophone", "hideWindows", "ejectDisks", "emptyTrash",
    ].map { SwitchID($0) }
}
