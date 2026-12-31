import XCTest

final class FocusHomeSummaryTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    /// Thursday 3 December 2026.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 15))! }

    private func summary(minutes: [Int: Double], goal: TimeInterval?) -> FocusHomeSummary {
        let sessions = minutes.map { day, length in
            FocusSession(
                start: calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 9))!, plannedSeconds: 1500,
                focusedSeconds: length * 60, task: "wisp", source: .app, finished: true, doNotDisturb: false)
        }
        return FocusHomeSummary(
            history: FocusHistory(sessions: sessions.sorted { $0.start < $1.start }, calendar: calendar),
            rule: FocusStreakRule(goal: goal, weekdays: FocusStreakRule.defaultWeekdays), now: now)
    }

    func testTodayWeekGoalAndStreak() {
        let summary = summary(minutes: [1: 130, 2: 125, 3: 80], goal: 7200)
        XCTAssertEqual(summary.today, 80 * 60)
        XCTAssertEqual(summary.weekTotal, 335 * 60)
        XCTAssertEqual(summary.streak, 2, "today can still be made")
        XCTAssertEqual(try XCTUnwrap(summary.goalShare), 2.0 / 3, accuracy: 0.001)
        XCTAssertEqual(summary.scale, 130 * 60)
    }

    func testBarsKnowTodayAndWhatIsToCome() {
        let bars = summary(minutes: [3: 80], goal: nil).bars
        XCTAssertEqual(bars.count, 7)
        XCTAssertEqual(bars.firstIndex(where: \.isToday), 3)
        XCTAssertEqual(bars.map(\.isFuture), [false, false, false, false, true, true, true])
    }

    func testALittleFocusIsTallerThanNone() {
        XCTAssertEqual(FocusBars.height(0, scale: 4 * 3600, area: 80), 3)
        XCTAssertEqual(FocusBars.height(5 * 60, scale: 4 * 3600, area: 80), 6)
        XCTAssertEqual(FocusBars.height(2 * 3600, scale: 4 * 3600, area: 80), 40)
        XCTAssertEqual(FocusBars.height(0, scale: 0, area: 80), 3)
    }

    func testNoGoalAndNothingYet() {
        let summary = summary(minutes: [:], goal: nil)
        XCTAssertNil(summary.goalShare)
        XCTAssertEqual(summary.today, 0)
        XCTAssertEqual(summary.streak, 0)
    }

    func testMoreThanTheGoalStaysFull() {
        XCTAssertEqual(summary(minutes: [3: 300], goal: 7200).goalShare, 1)
    }
}
