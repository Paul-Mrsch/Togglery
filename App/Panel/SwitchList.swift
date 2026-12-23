import SwiftUI
import Switches
import ToggleryCore

struct SwitchList: View {
    @Environment(SwitchStore.self) private var store

    var body: some View {
        VStack(spacing: 2) {
            ForEach(store.visibleItems, id: \.id) { SwitchRow(item: $0) }
        }
    }
}

struct SwitchRow: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    @State private var isHovered = false

    private var state: SwitchState { store.state(item.id) }
    private var isBusy: Bool { store.busy.contains(item.id) }

    var body: some View {
        VStack(spacing: 4) {
            main
            if item.hasLevel, let level = state.level { LevelSlider(item: item, level: level) }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(isHovered ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .onHover { isHovered = $0 }
        .disabled(!state.isAvailable)
        .opacity(state.isAvailable ? 1 : 0.5)
        .help(state.visibleDetail ?? "")
    }

    private var main: some View {
        HStack(spacing: 10) {
            SwitchIcon(symbol: item.symbol, isOn: state.isOn, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                if let detail = state.visibleDetail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if !state.options.isEmpty, item.kind != .picker { OptionsMenu(item: item, options: state.options) }
            control
        }
        .disabled(isBusy)
    }

    @ViewBuilder private var control: some View {
        switch item.kind {
        case .toggle:
            Toggle(item.title, isOn: Binding(get: { state.isOn }, set: { _ in activate() }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        case .action:
            Button(action: activate) {
                Image(systemName: "play.fill").imageScale(.small)
            }
            .accessibilityLabel("\(L("Run")) – \(item.title)")
            .controlSize(.small)
        case .picker:
            Menu {
                OptionButtons(item: item, options: state.options)
            } label: {
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .controlSize(.small)
            .accessibilityLabel("\(L("Options")) – \(item.title)")
        }
    }

    private func activate() { Task { await store.activate(item.id) } }
}

struct LevelSlider: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    let level: Double
    /// Where the user holds the slider. The real level follows, sometimes rounded by the device.
    @State private var held: Double?

    var body: some View {
        Slider(value: Binding(
            get: { held ?? level },
            set: { value in
                held = value
                Task { await store.setLevel(value, for: item.id) }
            }
        ), in: 0...1) { isEditing in
            if !isEditing { held = nil }
        }
        .controlSize(.small)
        .opacity(store.state(item.id).isLevelIdle ? 0.5 : 1)
        .accessibilityLabel("\(item.levelTitle ?? "") – \(item.title)")
    }
}

struct SwitchIcon: View {
    let symbol: String
    let isOn: Bool
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: size, height: size)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .circle)
            .accessibilityHidden(true)
    }
}

struct OptionsMenu: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    let options: [SwitchOption]

    var body: some View {
        Menu {
            OptionButtons(item: item, options: options)
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("\(L("Options")) – \(item.title)")
    }
}

struct OptionButtons: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    let options: [SwitchOption]

    private var sections: [String?] {
        options.reduce(into: []) { sections, option in
            if !sections.contains(option.section) { sections.append(option.section) }
        }
    }

    var body: some View {
        ForEach(sections, id: \.self) { section in
            if let section {
                Section(section) { toggles(options.filter { $0.section == section }) }
            } else {
                toggles(options.filter { $0.section == nil })
            }
        }
    }

    private func toggles(_ options: [SwitchOption]) -> some View {
        ForEach(options) { option in
            Toggle(option.title, isOn: Binding(
                get: { option.isSelected },
                set: { _ in Task { await store.select(option.id, for: item.id) } }
            ))
        }
    }
}

extension SwitchState {
    var isAvailable: Bool { availability == .available }

    /// The reason why the switch is unavailable, or its detail.
    var visibleDetail: String? {
        if case .unsupported(let reason) = availability { return reason }
        return detail
    }
}
