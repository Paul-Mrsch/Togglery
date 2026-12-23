import Foundation
import Testing
@testable import ToggleryCore

struct DailyScheduleTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private let night = DailySchedule(start: 20 * 60, end: 7 * 60)

    @Test func crossesMidnight() {
        #expect(!night.contains(date(10, 19, 59), calendar: calendar))
        #expect(night.contains(date(10, 20), calendar: calendar))
        #expect(night.contains(date(11, 3), calendar: calendar))
        #expect(!night.contains(date(11, 7), calendar: calendar))
    }

    @Test func staysWithinADay() {
        let day = DailySchedule(start: 9 * 60, end: 17 * 60)
        #expect(day.contains(date(10, 12), calendar: calendar))
        #expect(!day.contains(date(10, 18), calendar: calendar))
    }

    @Test func findsTheChangesAround() {
        #expect(night.nextChange(after: date(10, 21), calendar: calendar) == date(11, 7))
        #expect(night.previousChange(before: date(10, 21), calendar: calendar) == date(10, 20))
        #expect(night.previousChange(before: date(10, 6), calendar: calendar) == date(9, 20))
        #expect(night.nextChange(after: date(10, 12), calendar: calendar) == date(10, 20))
    }

    @Test func sameTimesMeanNever() {
        #expect(!DailySchedule(start: 60, end: 60).contains(date(10, 1), calendar: calendar))
    }
}

struct DisplayModeTests {
    private func mode(_ id: Int32, _ width: Int, _ height: Int, scale: Int = 1, rate: Double = 60) -> DisplayMode {
        DisplayMode(id: id, width: width, height: height, pixelWidth: width * scale, refreshRate: rate)
    }

    @Test func keepsTheBestModeOfEachSize() {
        let modes = [mode(1, 1280, 800), mode(2, 1280, 800, scale: 2), mode(3, 1280, 800, scale: 2, rate: 120), mode(4, 1920, 1200, scale: 2)]
        #expect(DisplayMode.choices(from: modes, current: nil, onlyHiDPI: true).map(\.id) == [4, 3])
    }

    @Test func alwaysListsTheCurrentMode() {
        let current = mode(1, 1280, 800)
        let modes = [mode(2, 1280, 800, scale: 2), current, mode(3, 1024, 640)]
        #expect(DisplayMode.choices(from: modes, current: current, onlyHiDPI: true).map(\.id) == [1])
        #expect(DisplayMode.choices(from: modes, current: current, onlyHiDPI: false).map(\.id) == [1, 3])
    }

    @Test func displayWithoutHiDPIKeepsItsModes() {
        let modes = [mode(1, 1920, 1080), mode(2, 1280, 720)]
        #expect(DisplayMode.choices(from: modes, current: nil, onlyHiDPI: true).map(\.id) == [1, 2])
    }
}
