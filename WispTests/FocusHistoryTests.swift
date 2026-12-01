import XCTest

final class FocusHistoryTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    /// Tuesday 1 December 2026.
    private let today = FocusDay(year: 2026, month: 12, day: 1)
    private let weekdays = FocusStreakRule.defaultWeekdays

    private func date(_ day: FocusDay, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
    }

    private func session(
        _ day: FocusDay, at hour: Int = 9, minutes: Double, task: String = "wisp", finished: Bool = true
    ) -> FocusSession {
        FocusSession(
            start: date(day, hour), plannedSeconds: 25 * 60, focusedSeconds: minutes * 60, task: task, source: .app,
            finished: finished, doNotDisturb: false)
    }

    private func day(_ offset: Int) -> FocusDay { today.adding(days: offset, calendar: calendar) }

    private func history(_ sessions: [FocusSession]) -> FocusHistory {
        FocusHistory(sessions: sessions, calendar: calendar)
    }

    // MARK: - Keeping sessions

    func testSessionsUnderFiveMinutesAreIgnored() {
        var history = history([])
        XCTAssertFalse(history.add(session(today, minutes: 4.9)))
        XCTAssertTrue(history.add(session(today, minutes: 5)))
        XCTAssertEqual(history.total(on: today), FocusDayTotal(seconds: 300, sessions: 1))
        XCTAssertEqual(self.history([session(today, minutes: 2)]).sessions, [])
    }

    func testStoppedEarlyCountsForTheTimeItRan() {
        let history = history([session(today, minutes: 18, finished: false)])
        XCTAssertEqual(history.total(on: today).seconds, 18 * 60)
    }

    func testASessionPastMidnightCountsForTheDayItStarted() {
        let late = session(day(-1), at: 23, minutes: 50)
        let history = history([late])
        XCTAssertEqual(history.total(on: day(-1)).seconds, 50 * 60)
        XCTAssertEqual(history.total(on: today).seconds, 0)
    }

    func testDayTotalsFollowDeletesAndClearing() {
        let first = session(today, minutes: 25)
        var history = history([first, session(today, at: 10, minutes: 30)])
        XCTAssertEqual(history.total(on: today).sessions, 2)
        history.delete(first.id)
        XCTAssertEqual(history.total(on: today), FocusDayTotal(seconds: 30 * 60, sessions: 1))
        history.clear()
        XCTAssertEqual(history.total(on: today), FocusDayTotal())
        XCTAssertNil(history.firstDay)
    }

    func testChangingTheTaskKeepsTheTime() {
        let one = session(today, minutes: 25, task: "Coding")
        var history = history([one])
        history.setTask("wisp", source: .manual, for: one.id)
        XCTAssertEqual(history.sessions(on: today).map(\.task), ["wisp"])
        XCTAssertEqual(history.total(on: today).seconds, 25 * 60)
    }

    func testSessionsStaySortedWhateverOrderTheyArrive() {
        var history = history([session(today, at: 14, minutes: 25)])
        history.add(session(today, at: 9, minutes: 25))
        XCTAssertEqual(history.sessions.map { calendar.component(.hour, from: $0.start) }, [9, 14])
    }

    // MARK: - Days and weeks

    func testDaysAcrossDaylightSaving() {
        let saturday = FocusDay(year: 2026, month: 3, day: 28)
        XCTAssertEqual(saturday.adding(days: 1, calendar: calendar), FocusDay(year: 2026, month: 3, day: 29))
        XCTAssertEqual(saturday.adding(days: 2, calendar: calendar), FocusDay(year: 2026, month: 3, day: 30))
        XCTAssertEqual(saturday.days(to: FocusDay(year: 2026, month: 3, day: 30), calendar: calendar), 2)
    }

    func testWeekRunsMondayToSunday() {
        let week = history([]).week(containing: today)
        XCTAssertEqual(week.first, FocusDay(year: 2026, month: 11, day: 30))
        XCTAssertEqual(week.last, FocusDay(year: 2026, month: 12, day: 6))
        // A Sunday belongs to the week before it.
        XCTAssertEqual(history([]).week(containing: day(-2)).first, FocusDay(year: 2026, month: 11, day: 23))
    }

    func testWeekTotalAndTheDifferenceWithLastWeekSoFar() {
        let history = history([
            session(day(-1), minutes: 60),  // Monday
            session(today, minutes: 30),  // Tuesday
            session(day(-8), minutes: 40),  // last Monday
            session(day(-7), minutes: 20),  // last Tuesday
            session(day(-6), minutes: 90),  // last Wednesday: not yet comparable
        ])
        XCTAssertEqual(history.weekTotal(today), 90 * 60)
        XCTAssertEqual(history.weekDifference(today), 30 * 60)
    }

    func testBarsScaleToTheHighestDayOrTheGoal() {
        let history = history([session(day(-1), minutes: 90)])
        let week = history.week(containing: today)
        XCTAssertEqual(history.barScale(week: week, goal: nil), 90 * 60)
        XCTAssertEqual(history.barScale(week: week, goal: 2 * 3600), 2 * 3600)
        XCTAssertEqual(history.barScale(week: week, goal: 3600), 90 * 60)
    }

    func testDailyAverageOverThirtyDaysOrFewerForAYoungHistory() {
        XCTAssertEqual(history([]).dailyAverage(today), 0)
        let young = history([session(day(-1), minutes: 60), session(today, minutes: 30)])
        XCTAssertEqual(young.dailyAverage(today), 45 * 60)
        let old = history([session(day(-40), minutes: 600), session(day(-29), minutes: 300)])
        XCTAssertEqual(old.dailyAverage(today), 10 * 60)
    }

    func testActiveDays() {
        let history = history([session(today, minutes: 5), session(today, at: 10, minutes: 25), session(day(-3), minutes: 6)])
        XCTAssertEqual(history.activeDays, 2)
    }

    // MARK: - Tasks

    func testTasksInAPeriodMostTimeFirst() {
        let history = history([
            session(day(-1), minutes: 25, task: "Figma"),
            session(today, minutes: 50, task: "wisp"),
            session(today, at: 11, minutes: 25, task: "wisp"),
            session(day(-2), minutes: 90, task: "Last week"),
        ])
        let (first, last) = history.range(.week, today)
        XCTAssertEqual(
            history.tasks(from: first, through: last),
            [
                FocusTaskTotal(task: "wisp", sessions: 2, seconds: 75 * 60),
                FocusTaskTotal(task: "Figma", sessions: 1, seconds: 25 * 60),
            ])
        XCTAssertEqual(history.range(.month, today).first, FocusDay(year: 2026, month: 12, day: 1))
        XCTAssertEqual(history.range(.year, today).first, FocusDay(year: 2026, month: 1, day: 1))
    }

    // MARK: - Streaks

    func testStreakNeedsTheGoalOrTwentyFiveMinutes() {
        let history = history([session(day(-1), minutes: 25), session(today, minutes: 60)])
        XCTAssertEqual(history.currentStreak(today, FocusStreakRule(goal: nil, weekdays: weekdays)), 2)
        XCTAssertEqual(history.currentStreak(today, FocusStreakRule(goal: 3600, weekdays: weekdays)), 1)
    }

    func testUnselectedDaysNeverBreakOrAddToTheStreak() {
        // Friday, (Saturday and Sunday empty), Monday.
        let history = history([session(day(-4), minutes: 30), session(day(-1), minutes: 30), session(day(-2), minutes: 30)])
        let rule = FocusStreakRule(goal: nil, weekdays: weekdays)
        XCTAssertEqual(history.currentStreak(today, rule), 2)
        XCTAssertEqual(history.currentStreak(day(-1), rule), 2)
    }

    func testTodayCannotBreakTheStreakUntilItIsOver() {
        let history = history([session(day(-1), minutes: 30), session(day(-4), minutes: 30)])
        let rule = FocusStreakRule(goal: nil, weekdays: weekdays)
        XCTAssertEqual(history.currentStreak(today, rule), 2)
        // Wednesday: Tuesday is over and was missed.
        XCTAssertEqual(history.currentStreak(day(1), rule), 0)
    }

    func testAMissedSelectedDayEndsTheStreak() {
        // Thursday 26 Nov missed, Friday 27 Nov and Monday 30 Nov met.
        let history = history([session(day(-6), minutes: 30), session(day(-4), minutes: 30), session(day(-1), minutes: 30)])
        XCTAssertEqual(history.currentStreak(today, FocusStreakRule(goal: nil, weekdays: weekdays)), 2)
    }

    func testNoSelectedDaysMeansNoStreak() {
        let history = history([session(today, minutes: 60)])
        XCTAssertEqual(history.currentStreak(today, FocusStreakRule(goal: nil, weekdays: [])), 0)
        XCTAssertEqual(history.longestStreak(today, FocusStreakRule(goal: nil, weekdays: [])), 0)
    }

    func testLongestStreak() {
        // Mon–Wed of the week of 16 Nov, a missed Thursday, then Friday 20 to Monday 23.
        let days = [-15, -14, -13, -11, -8, -7, -1].map(day)
        let history = history(days.map { session($0, minutes: 30) })
        let rule = FocusStreakRule(goal: nil, weekdays: weekdays)
        // The 16th–18th (3); the 20th, 23rd, 24th (3); the 30th and today with today unmet.
        XCTAssertEqual(history.longestStreak(today, rule), 3)
        var more = history
        more.add(session(day(-2), minutes: 30))  // Sunday: not selected, changes nothing
        XCTAssertEqual(more.longestStreak(today, rule), 3)
        let everyDay = FocusStreakRule(goal: nil, weekdays: Set(1...7))
        XCTAssertEqual(history.longestStreak(today, everyDay), 3)
    }

    // MARK: - Heatmap

    func testHeatmapLevels() {
        let history = history([
            session(day(-4), minutes: 10), session(day(-3), minutes: 45), session(day(-2), minutes: 90),
            session(day(-1), minutes: 120),
        ])
        let goal: TimeInterval = 2 * 3600
        XCTAssertEqual(history.level(today, threshold: goal), 0)
        XCTAssertEqual(history.level(day(-4), threshold: goal), 1)
        XCTAssertEqual(history.level(day(-3), threshold: goal), 2)
        XCTAssertEqual(history.level(day(-2), threshold: goal), 3)
        XCTAssertEqual(history.level(day(-1), threshold: goal), 4)
    }

    func testHeatmapIs52WeeksEndingWithThisWeek() {
        let weeks = history([]).heatmapWeeks(today)
        XCTAssertEqual(weeks.count, 52)
        XCTAssertTrue(weeks.allSatisfy { $0.count == 7 })
        XCTAssertEqual(weeks.last?.first, FocusDay(year: 2026, month: 11, day: 30))
        XCTAssertEqual(weeks.first?.first, FocusDay(year: 2025, month: 12, day: 8))
    }

    func testMonthLabelsSitWhereAMonthStarts() {
        let history = history([])
        let weeks = history.heatmapWeeks(today)
        let starts = history.monthStarts(weeks)
        // The first column starts on Monday 8 December 2025: mid-month, so no label there.
        XCTAssertEqual(starts.first?.month, 1)
        XCTAssertEqual(starts.count, 11)
        XCTAssertEqual(starts.map(\.month), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
        let firstOfJanuary = weeks[starts[0].column][0]
        XCTAssertEqual(firstOfJanuary, FocusDay(year: 2026, month: 1, day: 5))
    }

    func testAnOlderSessionWithoutAnEndStillReadsOne() throws {
        let json = Data(
            #"{"version":1,"sessions":[{"id":"6F1C2D3E-0000-4000-8000-000000000001","start":"2026-12-01T08:10:00Z","plannedSeconds":1500,"focusedSeconds":1380,"task":"wisp","source":"app","finished":false,"doNotDisturb":false}]}"#
                .utf8)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("focus-history.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try json.write(to: url)
        let session = try XCTUnwrap(FocusHistoryFile.load(from: url, calendar: calendar).sessions.first)
        XCTAssertNil(session.end)
        XCTAssertEqual(session.shownEnd, session.start.addingTimeInterval(1380))
        // Nothing was set aside: the file was fine.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["focus-history.json"])
    }

    // MARK: - Goal suggestion

    func testGoalIsSuggestedAfterSevenActiveDays() {
        let six = history((1...6).map { session(day(-$0), minutes: 70) })
        XCTAssertNil(six.suggestedGoal(today))
        var seven = six
        seven.add(session(day(-7), minutes: 80))
        // Average 71.4 minutes → 1h 15m.
        XCTAssertEqual(seven.suggestedGoal(today), 75 * 60)
    }

    // MARK: - File

    func testTheFileRoundTripsAndIsPrivate() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("focus-history.json")
        XCTAssertEqual(FocusHistoryFile.load(from: url, calendar: calendar), history([]))

        let history = history([session(day(-1), at: 23, minutes: 50), session(today, minutes: 18, finished: false)])
        try FocusHistoryFile.write(try FocusHistoryFile.data(history), to: url)
        try FocusHistoryFile.write(try FocusHistoryFile.data(history), to: url)

        let loaded = FocusHistoryFile.load(from: url, calendar: calendar)
        XCTAssertEqual(loaded.sessions.map(\.id), history.sessions.map(\.id))
        XCTAssertEqual(loaded.total(on: day(-1)).seconds, 50 * 60)
        XCTAssertEqual(loaded.sessions.last?.finished, false)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["focus-history.json"])
    }

    func testAnUnreadableFileIsSetAsideNotOverwritten() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("focus-history.json")
        try Data("not json".utf8).write(to: url)
        let now = date(today, 22, 15)

        let loaded = FocusHistoryFile.load(from: url, calendar: calendar, now: now)
        XCTAssertEqual(loaded.sessions, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        // The stamp is in the Mac's own time zone.
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(names.count, 1)
        XCTAssertTrue(names[0].hasPrefix("focus-history-unreadable-202612"))
        let aside = folder.appendingPathComponent(names[0])
        XCTAssertEqual(try Data(contentsOf: aside), Data("not json".utf8))
    }

    func testSessionsThatCannotBeReadAreSkippedAndTheFileKept() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("focus-history.json")
        let good = session(today, minutes: 25)
        try FocusHistoryFile.write(try FocusHistoryFile.data(history([good])), to: url)
        // A later version added a source this one doesn't know.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var sessions = try XCTUnwrap(json["sessions"] as? [[String: Any]])
        var future = sessions[0]
        future["id"] = UUID().uuidString
        future["source"] = "browser"
        sessions.append(future)
        json["sessions"] = sessions
        try JSONSerialization.data(withJSONObject: json).write(to: url)

        let loaded = FocusHistoryFile.load(from: url, calendar: calendar)
        XCTAssertEqual(loaded.sessions.map(\.id), [good.id])
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        XCTAssertEqual(names.count, 2)
        XCTAssertTrue(names.contains("focus-history.json"))
        XCTAssertTrue(names.contains { $0.hasPrefix("focus-history-unreadable-") })
        // The readable session is back on disk without waiting for a save: a second launch
        // still has it.
        XCTAssertEqual(FocusHistoryFile.load(from: url, calendar: calendar).sessions.map(\.id), [good.id])
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }
}
