import SwiftUI
import Switches
import ToggleryCore

struct SwitchGrid: View {
    @Environment(SwitchStore.self) private var store
    private let columns = 3

    var body: some View {
        let rows = panelRows(store.visibleItems, columns: columns, isWide: \.hasLevel)
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(rows, id: \.first?.id) { row in
                GridRow {
                    if row[0].hasLevel {
                        // Same as in the list, on a tile as wide as the grid.
                        SwitchRow(item: row[0])
                            .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 12))
                            .gridCellColumns(columns)
                    } else {
                        ForEach(row, id: \.id) { SwitchTile(item: $0) }
                        // Keeps the tiles of a short row as narrow as the others.
                        ForEach(row.count..<columns, id: \.self) { _ in Color.clear.frame(height: 0) }
                    }
                }
            }
        }
    }
}

private struct SwitchTile: View {
    @Environment(SwitchStore.self) private var store
    let item: any SwitchItem
    @State private var isHovered = false

    private var state: SwitchState { store.state(item.id) }

    var body: some View {
        tile
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .overlay(alignment: .topTrailing) {
                if !state.options.isEmpty, item.kind != .picker {
                    OptionsMenu(item: item, options: state.options).padding(4)
                }
            }
            .disabled(!state.isAvailable || store.busy.contains(item.id))
            .opacity(state.isAvailable ? 1 : 0.5)
            .help([item.title, state.visibleDetail].compactMap(\.self).joined(separator: "\n"))
            .accessibilityValue(state.visibleDetail ?? "")
            .accessibilityAddTraits(state.isOn ? .isSelected : [])
    }

    @ViewBuilder private var tile: some View {
        if item.kind == .picker {
            Menu { OptionButtons(item: item, options: state.options) } label: { label }
                .menuStyle(.button)
                .menuIndicator(.hidden)
        } else {
            Button { Task { await store.activate(item.id) } } label: { label }
                .contextMenu {
                    if !state.options.isEmpty { OptionButtons(item: item, options: state.options) }
                }
        }
    }

    private var label: some View {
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
}
