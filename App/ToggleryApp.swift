import SwiftUI
import Switches
import ToggleryCore

@main
struct ToggleryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Togglery", systemImage: "switch.2") {
            PanelView()
                .environment(delegate.store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(delegate.store)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SwitchStore(items: Catalog.makeItems(), defaultVisible: Catalog.defaultVisible)
    private lazy var controlCenter = ControlCenterBridge(store: store)

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if Snapshots.renderIfRequested(store: store) || Diagnostics.printIfRequested(store: store) { return }
        #endif
        GlobalShortcuts.register(store: store)
        controlCenter?.start()
        WelcomeWindow.showOnce(store: store)
    }
}
