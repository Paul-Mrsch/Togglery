# Changelog

## 0.1.2

- macOS 27.3 moved the permission that Lock Keyboard needs to "System & App Protection Override". Togglery now names it, explains the steps and opens the right page, even when macOS no longer shows its own prompt.
- Lock Keyboard asks for the permission again when only some apps were allowed, which is not enough to lock the keyboard.

## 0.1.1

- Togglery no longer quits when a Bluetooth device connects or disconnects. It could happen right after login, as if the app had not opened.

## 0.1.0

First version.

- Menu bar panel as a list or a grid, with custom order and selection.
- 29 switches, global keyboard shortcuts, open at login, English and French.
- Dark Mode by hand, from sunset to sunrise, or at set times.
- Welcome window and a Permissions tab in the settings.
- Volume sliders, mute, and choice of the audio output and input, updated live.
- Administrator helper for the energy modes, set separately for the battery and the power adapter.
- Keep Awake with the lid closed. Ends when the battery reaches 10%, and normal sleep always comes back.
- Two Control Center controls, one for switches and one for actions. They open the app when it is closed.
- Settings changed outside of the app are followed live.
- Home Assistant lights, plugs, virtual switches, scenes and scripts as switches, with live states and brightness.
- Automatic updates, signed.
