import KeyboardShortcuts
import SwiftUI
import Switches
import ToggleryCore

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab(L("General"), systemImage: "gearshape") { GeneralSettings() }
            Tab(L("Switches"), systemImage: "switch.2") { SwitchSettings() }
            Tab("Home Assistant", systemImage: "house") { HomeAssistantSettings() }
            Tab(L("Shortcuts"), systemImage: "keyboard") { ShortcutSettings() }
            Tab(L("Permissions"), systemImage: "hand.raised") { PermissionSettings() }
            Tab(L("About"), systemImage: "info.circle") { AboutView() }
        }
        .frame(width: 580, height: 460)
    }
}

struct GeneralSettings: View {
    @Environment(SwitchStore.self) private var store
    @State private var launchAtLogin = LaunchAtLogin()

    private var darkMode: DarkModeSwitch? { store.items.lazy.compactMap { $0 as? DarkModeSwitch }.first }

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle(L("Open at login"), isOn: Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) }))
                if let error = launchAtLogin.lastError {
                    Text(L("This setting could not be changed: %@", error)).font(.caption).foregroundStyle(.red)
                }
                Toggle(L("Ask before deleting"), isOn: $store.asksConfirmation)
            }
            Section {
                Picker(L("Panel"), selection: $store.layout) {
                    Text(L("List")).tag(PanelLayout.list)
                    Text(L("Grid")).tag(PanelLayout.grid)
                }
                .pickerStyle(.segmented)
            }
            if let darkMode { DarkModeSettings(item: darkMode) }
            Section(L("Control Center")) {
                Text(L("Add your switches to Control Center or the menu bar: open Control Center, click Edit Controls, then choose Togglery."))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// The times used by Dark Mode's "At set times" option.
private struct DarkModeSettings: View {
    @Environment(SwitchStore.self) private var store
    let item: DarkModeSwitch

    /// Read from the store, which knows when macOS's own setting changes.
    private var mode: DarkModeSwitch.Mode {
        store.state(item.id).options.first(where: \.isSelected).flatMap { .init(rawValue: $0.id) } ?? item.mode
    }

    var body: some View {
        Section {
            Picker(L("Dark Mode"), selection: Binding(
                get: { mode },
                set: { mode in Task { await store.select(mode.rawValue, for: item.id) } }
            )) {
                Text(L("Change manually")).tag(DarkModeSwitch.Mode.manual)
                Text(L("From sunset to sunrise")).tag(DarkModeSwitch.Mode.sun)
                Text(L("At set times")).tag(DarkModeSwitch.Mode.custom)
            }
            if mode == .custom {
                LabeledContent(L("Dark Mode from")) {
                    HStack {
                        DatePicker("", selection: time(\.start), displayedComponents: .hourAndMinute).labelsHidden()
                        Text(L("to"))
                        DatePicker("", selection: time(\.end), displayedComponents: .hourAndMinute).labelsHidden()
                    }
                }
            }
        }
    }

    private func time(_ minute: WritableKeyPath<DailySchedule, Int>) -> Binding<Date> {
        Binding {
            let value = item.schedule[keyPath: minute]
            return Calendar.current.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            item.schedule[keyPath: minute] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }
}

struct SwitchSettings: View {
    @Environment(SwitchStore.self) private var store

    var body: some View {
        List {
            Section {
                ForEach(store.visibleItems, id: \.id) { item in
                    row(item, isVisible: true)
                }
                .onMove(perform: store.move)
            } header: {
                Text(L("Shown in the panel"))
            } footer: {
                Text(L("Drag to reorder.")).font(.caption).foregroundStyle(.secondary)
            }
            if !store.hiddenItems.isEmpty {
                Section(L("Available")) {
                    ForEach(store.hiddenItems, id: \.id) { row($0, isVisible: false) }
                }
            }
        }
    }

    private func row(_ item: any SwitchItem, isVisible: Bool) -> some View {
        HStack {
            Label(item.title, systemImage: item.symbol)
            Spacer()
            Button(
                "\(isVisible ? L("Remove") : L("Add")) – \(item.title)",
                systemImage: isVisible ? "minus.circle.fill" : "plus.circle.fill"
            ) {
                withAnimation { store.setVisible(!isVisible, item.id) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(isVisible ? .red : .green)
        }
    }
}

struct ShortcutSettings: View {
    @Environment(SwitchStore.self) private var store

    var body: some View {
        Form {
            ForEach(store.items.filter { $0.kind != .picker }, id: \.id) { item in
                LabeledContent {
                    ShortcutRecorder(name: item.id.shortcutName)
                } label: {
                    Label(item.title, systemImage: item.symbol)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// The library's own field is too narrow for its French text.
private struct ShortcutRecorder: NSViewRepresentable {
    let name: KeyboardShortcuts.Name

    func makeNSView(context: Context) -> KeyboardShortcuts.RecorderCocoa { .init(for: name) }
    func updateNSView(_ view: KeyboardShortcuts.RecorderCocoa, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: KeyboardShortcuts.RecorderCocoa, context: Context) -> CGSize? {
        CGSize(width: 190, height: nsView.intrinsicContentSize.height)
    }
}

struct AboutView: View {
    @Environment(Updater.self) private var updater
    @State private var showsLicenses = false
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        @Bindable var updater = updater
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text(verbatim: "Togglery").font(.title.bold())
            Text(L("Version %@", version)).foregroundStyle(.secondary)
            if updater.isAvailable {
                Button(L("Check for Updates…"), action: updater.check)
                Toggle(L("Check automatically"), isOn: $updater.checksAutomatically)
            }
            Text(L("Free software under the GPL v3 license.")).font(.callout).padding(.top, 8)
            HStack {
                Link(L("Source Code"), destination: URL(string: "https://github.com/Paul-Mrsch/Togglery")!)
                Button(L("Licenses")) { showsLicenses = true }.buttonStyle(.link)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showsLicenses) { LicensesView() }
    }
}

/// The licenses of the libraries, which must come with every copy of the app.
private struct LicensesView: View {
    @Environment(\.dismiss) private var dismiss
    private let text = Bundle.main.url(forResource: "ThirdPartyLicenses", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        VStack {
            ScrollView { Text(text).font(.caption.monospaced()).textSelection(.enabled).padding() }
            Button(L("Close")) { dismiss() }.keyboardShortcut(.defaultAction).padding(.bottom)
        }
        .frame(width: 540, height: 400)
    }
}
