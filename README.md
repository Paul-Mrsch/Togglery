# Togglery

Every switch of your Mac in the menu bar: hide the desktop icons, keep the Mac awake, mute the microphone, empty the Trash, and more. Free and open source (GPL v3).

<p><img src="docs/panel-grid.png" width="330" alt="Togglery's panel as a grid"> <img src="docs/panel-list.png" width="330" alt="Togglery's panel as a list"></p>

## Install

Requires macOS 26 or later.

Download the disk image from the [latest release](https://github.com/Paul-Mrsch/Togglery/releases/latest), or use Homebrew:

```bash
brew tap Paul-Mrsch/togglery https://github.com/Paul-Mrsch/Togglery
brew install --cask paul-mrsch/togglery/togglery
```

Once a day, Togglery asks GitHub whether there is a new version. You can turn this off in Settings › About. It collects nothing.

## Switches

Desktop icons · Widgets · Stage Manager · Hidden files · Dock · Windows · Dark Mode · Night Shift · True Tone · Resolution · Keep awake · Screen saver · Display off · Lock screen · Clean screen · Lock keyboard · Do Not Disturb · Headphones · Sound and microphone volume · Audio output and input · Music · Eject disks · Clipboard · Trash · Xcode cache · Low Power Mode · Energy mode

As a list or a grid, in the order you choose, each with an optional keyboard shortcut. In English and French.

**Home Assistant:** use your lights, plugs, virtual switches, scenes and scripts like any other switch. The access token stays in your Keychain and is only sent to the address you typed. Locks, alarms and doors are not offered.

## Build

Requires macOS 26, Xcode 26.6 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig   # then enter your Apple team
xcodegen generate
open Togglery.xcodeproj
```

Unit tests: `swift test --package-path Packages/ToggleryKit`

Release: `scripts/release.sh`, which explains what it needs. `scripts/release.sh --test` tries it without an Apple certificate for distribution.

## How it is made

| Folder | Role |
|---|---|
| `App` | Menu bar panel, settings, keyboard shortcuts |
| `Controls` | Control Center extension, sandboxed: it only passes requests to the app |
| `Helper` | Administrator helper with a fixed list of commands. It only answers to the app, checked by its signature, and restores normal sleep if the app or the helper stops |
| `Packages/ToggleryKit` | Switch model (`ToggleryCore`), one file per switch (`Switches`), Home Assistant client (`HomeAssistant`), undocumented macOS features (`SystemBridge`) |

To add a switch, implement `SwitchItem`, add it to `Catalog`, and add its texts to both `Localizable.strings`.

Some switches rely on macOS features that Apple does not document, so Togglery cannot be on the App Store.

---

**Français** : tous les interrupteurs de votre Mac dans la barre des menus. Logiciel libre, en français et en anglais.

Togglery is an independent project. It is not affiliated with Apple or with any similar app.
