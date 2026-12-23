import Testing
@testable import ToggleryCore

struct PanelRowsTests {
    private func rows(_ items: [String]) -> [[String]] { panelRows(items, columns: 3) { $0.hasPrefix("W") } }

    @Test func fillsRowsInOrder() {
        #expect(rows(["a", "b", "c", "d"]) == [["a", "b", "c"], ["d"]])
        #expect(rows([]) == [])
    }

    @Test func wideItemsStandAloneWithoutLeavingGaps() {
        #expect(rows(["W1", "a", "W2", "b", "c", "d"]) == [["W1"], ["a", "b", "c"], ["W2"], ["d"]])
        #expect(rows(["a", "W1", "W2"]) == [["a"], ["W1"], ["W2"]])
    }
}
