import KeyboardShortcuts
import SwiftUI
import Switches
import ToggleryCore

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab(L("General"), systemImage: "gearshape") { GeneralSettings() }
            Tab(L("Switches"), systemImage: "switch.2") { SwitchSettings() }
            Tab(L("Shortcuts"), systemImage: "keyboard") { ShortcutSettings() }
            Tab(L("About"), systemImage: "info.circle") { AboutView() }
        }
        .frame(width: 480, height: 440)
    }
}

struct GeneralSettings: View {
    @Environment(SwitchStore.self) private var store
    @State private var launchAtLogin = LaunchAtLogin()

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle(L("Open at login"), isOn: Binding(get: { launchAtLogin.isEnabled }, set: launchAtLogin.setEnabled))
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
        }
        .formStyle(.grouped)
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
            ForEach(store.items, id: \.id) { item in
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
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "switch.2").font(.system(size: 48)).foregroundStyle(.tint)
            Text(verbatim: "Togglery").font(.title.bold())
            Text(L("Version %@", version)).foregroundStyle(.secondary)
            Text(L("Free software under the GPL v3 license.")).font(.callout)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
