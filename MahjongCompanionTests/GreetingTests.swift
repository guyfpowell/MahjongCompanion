import Foundation
import Testing
@testable import MahjongCompanion

@Suite("Greeting")
struct GreetingTests {
    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(hour: Int, minute: Int = 0, in c: Calendar) -> Date {
        c.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: hour, minute: minute))!
    }

    @Test func changesAtFiveTwelveAndFive() {
        let c = calendar("Europe/London")
        #expect(Greeting.text(at: date(hour: 4, minute: 59, in: c), calendar: c) == "Good evening")
        #expect(Greeting.text(at: date(hour: 5, in: c), calendar: c) == "Good morning")
        #expect(Greeting.text(at: date(hour: 11, minute: 59, in: c), calendar: c) == "Good morning")
        #expect(Greeting.text(at: date(hour: 12, in: c), calendar: c) == "Good afternoon")
        #expect(Greeting.text(at: date(hour: 16, minute: 59, in: c), calendar: c) == "Good afternoon")
        #expect(Greeting.text(at: date(hour: 17, in: c), calendar: c) == "Good evening")
        #expect(Greeting.text(at: date(hour: 0, in: c), calendar: c) == "Good evening")
    }

    @Test func usesLocalTimeNotUTC() {
        let instant = date(hour: 8, in: calendar("America/New_York"))   // 13:00 in London
        #expect(Greeting.text(at: instant, calendar: calendar("America/New_York")) == "Good morning")
        #expect(Greeting.text(at: instant, calendar: calendar("Europe/London")) == "Good afternoon")
    }
}
