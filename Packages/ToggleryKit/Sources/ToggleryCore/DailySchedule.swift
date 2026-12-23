import Foundation

/// A period that comes back every day, possibly across midnight. Times are minutes since midnight.
public struct DailySchedule: Equatable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        return start <= end ? (start..<end).contains(minute) : minute >= start || minute < end
    }

    public func nextChange(after date: Date, calendar: Calendar = .current) -> Date? {
        change(from: date, .forward, calendar)
    }

    /// The last time the period started or ended.
    public func previousChange(before date: Date, calendar: Calendar = .current) -> Date? {
        change(from: date, .backward, calendar)
    }

    private func change(from date: Date, _ direction: Calendar.SearchDirection, _ calendar: Calendar) -> Date? {
        let dates = [start, end].compactMap { minute in
            calendar.nextDate(
                after: date, matching: DateComponents(hour: minute / 60, minute: minute % 60, second: 0),
                matchingPolicy: .nextTime, direction: direction
            )
        }
        return direction == .forward ? dates.min() : dates.max()
    }
}
