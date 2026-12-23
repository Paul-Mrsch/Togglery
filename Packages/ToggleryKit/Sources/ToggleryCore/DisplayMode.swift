import Foundation

public struct DisplayMode: Equatable, Sendable {
    /// macOS's identifier for this mode.
    public let id: Int32
    public let width: Int
    public let height: Int
    public let pixelWidth: Int
    public let refreshRate: Double

    public init(id: Int32, width: Int, height: Int, pixelWidth: Int, refreshRate: Double) {
        self.id = id
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.refreshRate = refreshRate
    }

    /// Several pixels per point: sharp text.
    public var isHiDPI: Bool { pixelWidth > width }

    /// One mode per size, the sharpest then the smoothest, largest size first. The current mode always stays.
    public static func choices(from modes: [DisplayMode], current: DisplayMode?, onlyHiDPI: Bool) -> [DisplayMode] {
        let filter = onlyHiDPI && modes.contains(where: \.isHiDPI)
        var best: [String: DisplayMode] = [:]
        for mode in modes where !filter || mode.isHiDPI || mode == current {
            let key = "\(mode.width)x\(mode.height)"
            guard let known = best[key] else { best[key] = mode; continue }
            if known == current { continue }
            if mode == current || (mode.pixelWidth, mode.refreshRate) > (known.pixelWidth, known.refreshRate) { best[key] = mode }
        }
        return best.values.sorted { ($0.width, $0.height) > ($1.width, $1.height) }
    }
}
