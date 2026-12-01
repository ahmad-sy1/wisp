import XCTest

/// The English texts: the test bundle has no translations.
final class FocusTimeTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    func testMinutesThenHoursWithTwoDigitMinutes() {
        XCTAssertEqual(FocusTime.text(0), "0m")
        XCTAssertEqual(FocusTime.text(59), "0m")
        XCTAssertEqual(FocusTime.text(50 * 60), "50m")
        XCTAssertEqual(FocusTime.text(59 * 60 + 59), "59m")
        XCTAssertEqual(FocusTime.text(3600), "1h 00m")
        XCTAssertEqual(FocusTime.text(65 * 60 + 59), "1h 05m")
        XCTAssertEqual(FocusTime.text(385 * 60), "6h 25m")
        XCTAssertEqual(FocusTime.text(-120), "0m")
    }

    func testGoalsInWholeHoursDropTheMinutes() {
        XCTAssertEqual(FocusTime.goal(2 * 3600), "2h")
        XCTAssertEqual(FocusTime.goal(90 * 60), "1h 30m")
        XCTAssertEqual(FocusTime.goal(45 * 60), "45m")
    }

    func testDifferenceWithLastWeek() {
        XCTAssertEqual(FocusTime.difference(65 * 60), "+1h 05m vs last week")
        XCTAssertEqual(FocusTime.difference(-20 * 60), "−20m vs last week")
        XCTAssertEqual(FocusTime.difference(59), "Same as last week")
        XCTAssertEqual(FocusTime.difference(-59), "Same as last week")
        XCTAssertEqual(FocusTime.difference(60), "+1m vs last week")
    }

    func testSignedIsTheShortDifference() {
        XCTAssertEqual(FocusTime.signed(65 * 60), "+1h 05m")
        XCTAssertEqual(FocusTime.signed(-20 * 60), "−20m")
        XCTAssertEqual(FocusTime.signed(30), "±0m")
    }

    func testDayNames() {
        let today = FocusDay(year: 2026, month: 12, day: 1)
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(FocusTime.dayName(today, today: today, calendar: calendar, locale: english), "Today")
        XCTAssertEqual(
            FocusTime.dayName(FocusDay(year: 2026, month: 11, day: 30), today: today, calendar: calendar, locale: english),
            "Yesterday")
        XCTAssertEqual(
            FocusTime.dayName(FocusDay(year: 2026, month: 11, day: 29), today: today, calendar: calendar, locale: english),
            "Sunday")
        XCTAssertEqual(
            FocusTime.dayName(FocusDay(year: 2026, month: 12, day: 3), today: today, calendar: calendar, locale: english),
            "Thursday")
        XCTAssertEqual(
            FocusTime.dayName(
                FocusDay(year: 2026, month: 11, day: 29), today: today, calendar: calendar, locale: Locale(identifier: "nl_NL")),
            "zondag")
    }
}

extension FocusTimeTests {
    func testStreakDaysRead() {
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(FocusTime.weekdays(FocusStreakRule.defaultWeekdays, calendar: calendar, locale: english), "Mon–Fri")
        XCTAssertEqual(FocusTime.weekdays(Set(1...7), calendar: calendar, locale: english), "Every day")
        XCTAssertEqual(FocusTime.weekdays([], calendar: calendar, locale: english), "No days")
        XCTAssertEqual(FocusTime.weekdays([1, 2, 4, 6], calendar: calendar, locale: english), "Mon, Wed, Fri, Sun")
        XCTAssertEqual(
            FocusTime.weekdays(FocusStreakRule.defaultWeekdays, calendar: calendar, locale: Locale(identifier: "nl_NL")),
            "ma–vr")
    }

    func testShortDate() {
        let day = FocusDay(year: 2026, month: 12, day: 1)
        XCTAssertEqual(FocusTime.shortDate(day, calendar: calendar, locale: Locale(identifier: "en_GB")), "Tue 1 Dec")
    }
}
