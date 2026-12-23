/// Lays out the grid: tiles by rows of `columns`, and items with a slider alone on their row. Such an item
/// waits for the row before it to be full, so that no gap is left in the middle of the grid.
public func panelRows<Item>(_ items: [Item], columns: Int, isWide: (Item) -> Bool) -> [[Item]] {
    var rows: [[Item]] = []
    var row: [Item] = []
    var waiting: [Item] = []
    func endRow() {
        if !row.isEmpty { rows.append(row) }
        rows += waiting.map { [$0] }
        row = []
        waiting = []
    }
    for item in items {
        if isWide(item) { waiting.append(item) } else { row.append(item) }
        if row.isEmpty || row.count == columns { endRow() }
    }
    endRow()
    return rows
}
