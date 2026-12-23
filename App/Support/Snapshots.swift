#if DEBUG
import SwiftUI
import Switches
import ToggleryCore

/// `Togglery --snapshots <folder>` draws the panel and the settings to PNG files, then quits.
@MainActor
enum Snapshots {
    static func renderIfRequested(home: HomeAssistantService) -> Bool {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--snapshots"), arguments.indices.contains(index + 1) else { return false }
        let folder = URL(filePath: arguments[index + 1], directoryHint: .isDirectory)
        Task {
            // Separate preferences, so that the user's own are left alone.
            let defaults = UserDefaults(suiteName: "togglery.snapshots")!
            defaults.removePersistentDomain(forName: "togglery.snapshots")
            await Diagnostics.connectToTestServer(home)
            // Those of the test server come first, to be seen without scrolling.
            let items = home.items + Catalog.makeItems()
            let store = SwitchStore(items: items, defaultVisible: items.map(\.id), defaults: defaults)
            await store.refreshVisible()
            try? await Task.sleep(for: .seconds(2))
            await store.refreshVisible()
            let updater = Updater()
            for dark in [false, true] {
                let suffix = dark ? "dark" : "light"
                for layout in PanelLayout.allCases {
                    store.layout = layout
                    await render(PanelView().environment(store).environment(updater), dark: dark, to: folder.appending(path: "panel-\(layout.rawValue)-\(suffix).png"))
                }
            }
            // Lets the previous panel finish closing, since closing cancels the question.
            try? await Task.sleep(for: .milliseconds(500))
            await store.activate(SwitchID("emptyTrash"))
            await render(PanelView().environment(store).environment(updater), dark: false, to: folder.appending(path: "panel-confirm.png"))
            let size = CGSize(width: 480, height: 440)
            await render(GeneralSettings().environment(store).frame(width: size.width, height: size.height), dark: false, to: folder.appending(path: "settings-general.png"))
            await render(SwitchSettings().environment(store).frame(width: size.width, height: size.height), dark: false, to: folder.appending(path: "settings-switches.png"))
            await render(ShortcutSettings().environment(store).frame(width: size.width, height: size.height), dark: false, to: folder.appending(path: "settings-shortcuts.png"))
            await render(AboutView().environment(updater).frame(width: size.width, height: size.height), dark: false, to: folder.appending(path: "settings-about.png"))
            await render(PermissionSettings().frame(width: size.width, height: size.height), dark: false, to: folder.appending(path: "settings-permissions.png"))
            await render(HomeAssistantSettings().environment(home).frame(width: 560, height: 640), dark: false, to: folder.appending(path: "settings-home-assistant.png"))
            await render(WelcomeView {}.environment(store), dark: false, to: folder.appending(path: "welcome.png"))
            if Diagnostics.usesTestServer { await home.disconnect() }
            NSApp.terminate(nil)
        }
        return true
    }

    private static func render(_ view: some View, dark: Bool, to url: URL) async {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: .init(x: -5000, y: -5000, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.orderBack(nil)
        try? await Task.sleep(for: .milliseconds(400))
        host.layoutSubtreeIfNeeded()
        if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.close()
    }
}
#endif
