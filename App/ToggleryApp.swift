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
                .environment(delegate.updater)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(delegate.store)
                .environment(delegate.home)
                .environment(delegate.updater)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let home: HomeAssistantService
    let store: SwitchStore
    let updater = Updater()
    private let macItems = Catalog.makeItems()
    private lazy var controlCenter = ControlCenterBridge(store: store)

    override init() {
        #if DEBUG
        home = Diagnostics.usesTestServer ? .forTesting() : HomeAssistantService()
        #else
        home = HomeAssistantService()
        #endif
        store = SwitchStore(items: macItems + home.items, defaultVisible: Catalog.defaultVisible)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if Snapshots.renderIfRequested(home: home) || Diagnostics.printIfRequested(store: store, home: home) { return }
        #endif
        home.onItemsChange = { [self] in
            store.setItems(macItems + home.items)
            GlobalShortcuts.register(store: store)
        }
        GlobalShortcuts.register(store: store)
        Task { await home.start() }
        controlCenter?.start()
        updater.start()
        WelcomeWindow.showOnce(store: store)
    }
}
