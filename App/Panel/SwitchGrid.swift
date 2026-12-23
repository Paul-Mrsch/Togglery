import SwiftUI
import Switches
import ToggleryCore

struct SwitchGrid: View {
    @Environment(SwitchStore.self) private var store
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(store.visibleItems, id: \.id) { SwitchTile(item: $0) }
        }
    }
}

private struct SwitchTile: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    @State private var isHovered = false

    private var state: SwitchState { store.state(item.id) }

    var body: some View {
        Button {
            Task { await store.activate(item.id) }
        } label: {
            VStack(spacing: 5) {
                SwitchIcon(symbol: item.symbol, isOn: state.isOn, size: 34)
                // Two lines are always reserved, so that every tile has the same height.
                Text(item.title)
                    .font(.caption)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
            .background(.quaternary.opacity(isHovered ? 0.9 : 0.45), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .contextMenu {
            if !state.options.isEmpty { OptionButtons(item: item, options: state.options) }
        }
        .overlay(alignment: .topTrailing) {
            if !state.options.isEmpty {
                OptionsMenu(item: item, options: state.options).padding(4)
            }
        }
        .disabled(!state.isAvailable || store.busy.contains(item.id))
        .opacity(state.isAvailable ? 1 : 0.5)
        .help([item.title, state.visibleDetail].compactMap(\.self).joined(separator: "\n"))
        .accessibilityValue(state.visibleDetail ?? "")
        .accessibilityAddTraits(state.isOn ? .isSelected : [])
    }
}
