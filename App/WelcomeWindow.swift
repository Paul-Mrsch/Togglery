import SwiftUI
import Switches
import ToggleryCore

/// Shown once: a menu bar app has no window, so nothing would tell that it started.
@MainActor
final class WelcomeWindow {
    private static let shownKey = "welcomeShown"
    private static var window: NSWindow?

    static func showOnce(store: SwitchStore) {
        guard !UserDefaults.standard.bool(forKey: shownKey) else { return }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WelcomeView { window.close() }.environment(store))
        window.setContentSize(window.contentView?.fittingSize ?? .zero)
        window.center()
        Self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        UserDefaults.standard.set(true, forKey: shownKey)
    }
}

struct WelcomeView: View {
    @Environment(SwitchStore.self) private var store
    @State private var launchAtLogin = LaunchAtLogin()
    let close: () -> Void

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 18) {
            Image(systemName: "switch.2").font(.system(size: 52)).foregroundStyle(.tint)
            Text(L("Welcome to Togglery")).font(.title.bold())
            VStack(spacing: 6) {
                Text(L("Your switches are in the menu bar, behind this icon."))
                Text(L("Togglery asks for a permission only when a switch needs it."))
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                Picker(L("Panel"), selection: $store.layout) {
                    Text(L("List")).tag(PanelLayout.list)
                    Text(L("Grid")).tag(PanelLayout.grid)
                }
                .pickerStyle(.segmented)
                Toggle(L("Open at login"), isOn: Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) }))
            }
            .frame(width: 240)
            Button(L("Get Started"), action: close)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(32)
        .frame(width: 400)
    }
}
