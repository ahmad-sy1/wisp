import Foundation

/// Focused time and sessions on one day: kept per day so views open without adding up
/// every session.
struct FocusDayTotal: Codable, Equatable, Sendable {
    var seconds: TimeInterval = 0
    var sessions = 0
}

/// A task's share of a period (Tasks in Settings → Focus → History).
struct FocusTaskTotal: Equatable, Sendable {
    let task: String
    let sessions: Int
    let seconds: TimeInterval
}

/// What counts as a streak day.
struct FocusStreakRule: Equatable, Sendable {
    /// The daily goal; without one a day needs 25 minutes.
    var goal: TimeInterval?
    /// The weekdays that count (1 is Sunday … 7 is Saturday). Other days never break a
    /// streak, and never add to it.
    var weekdays: Set<Int>

    static let defaultWeekdays: Set<Int> = [2, 3, 4, 5, 6]
    static let goallessMinimum: TimeInterval = 25 * 60

    var threshold: TimeInterval { goal ?? Self.goallessMinimum }
}

/// The focus history: every session kept, the totals per day, and what is worked out from
/// them (weeks, tasks, streaks, the heatmap, a goal to suggest).
///
/// Pure: no clock, no files. "Today" is always passed in, so a new day simply starts when
/// a view asks; nothing needs to run at midnight. Weeks start on Monday.
struct FocusHistory: Equatable, Sendable {
    /// Shorter sessions aren't kept. A day with at least this much focus is an active day.
    static let minimumSeconds: TimeInterval = 5 * 60

    private(set) var sessions: [FocusSession]
    private(set) var days: [FocusDay: FocusDayTotal]
    let calendar: Calendar

    init(sessions: [FocusSession] = [], calendar: Calendar) {
        var calendar = calendar
        calendar.firstWeekday = 2
        self.calendar = calendar
        self.sessions = sessions.filter { $0.focusedSeconds >= Self.minimumSeconds }.sorted { $0.start < $1.start }
        self.days = [:]
        for session in self.sessions { count(session, sign: 1) }
    }

    static func == (a: FocusHistory, b: FocusHistory) -> Bool { a.sessions == b.sessions }

    func day(of session: FocusSession) -> FocusDay { FocusDay(session.start, calendar: calendar) }

    // MARK: - Changes

    /// Keeps a session, unless it is shorter than five minutes. Returns whether it was kept.
    @discardableResult
    mutating func add(_ session: FocusSession) -> Bool {
        guard session.focusedSeconds >= Self.minimumSeconds else { return false }
        let index = sessions.firstIndex { $0.start > session.start } ?? sessions.endIndex
        sessions.insert(session, at: index)
        count(session, sign: 1)
        return true
    }

    mutating func delete(_ id: FocusSession.ID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        count(sessions[index], sign: -1)
        sessions.remove(at: index)
    }

    /// Gives a session another task; the time stays where it was.
    mutating func setTask(_ task: String, source: FocusSession.Source, for id: FocusSession.ID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].task = task
        sessions[index].source = source
    }

    mutating func clear() {
        sessions = []
        days = [:]
    }

    private mutating func count(_ session: FocusSession, sign: Int) {
        let key = day(of: session)
        var total = days[key] ?? FocusDayTotal()
        total.seconds += Double(sign) * session.focusedSeconds
        total.sessions += sign
        days[key] = total.sessions > 0 ? total : nil
    }

    // MARK: - Days and weeks

    var firstDay: FocusDay? { sessions.first.map(day(of:)) }

    func total(on day: FocusDay) -> FocusDayTotal { days[day] ?? FocusDayTotal() }

    func sessions(on day: FocusDay) -> [FocusSession] {
        sessions.filter { self.day(of: $0) == day }
    }

    /// Monday to Sunday of the week `day` is in.
    func week(containing day: FocusDay) -> [FocusDay] {
        let offset = (day.weekday(calendar: calendar) + 5) % 7
        let monday = day.adding(days: -offset, calendar: calendar)
        return (0..<7).map { monday.adding(days: $0, calendar: calendar) }
    }

    func seconds(from first: FocusDay, through last: FocusDay) -> TimeInterval {
        days.filter { $0.key >= first && $0.key <= last }.reduce(0) { $0 + $1.value.seconds }
    }

    /// This week so far.
    func weekTotal(_ today: FocusDay) -> TimeInterval {
        seconds(from: week(containing: today)[0], through: today)
    }

    /// This week so far against last week up to the same weekday, so on a Thursday it
    /// compares Monday–Thursday with Monday–Thursday.
    func weekDifference(_ today: FocusDay) -> TimeInterval {
        let monday = week(containing: today)[0]
        let lastMonday = monday.adding(days: -7, calendar: calendar)
        let lastSameDay = today.adding(days: -7, calendar: calendar)
        return weekTotal(today) - seconds(from: lastMonday, through: lastSameDay)
    }

    /// What the week's bars are scaled to: the highest day, or the goal when it is higher.
    func barScale(week: [FocusDay], goal: TimeInterval?) -> TimeInterval {
        max(week.map { total(on: $0).seconds }.max() ?? 0, goal ?? 0)
    }

    /// The average per day over the last 30 days (today included), or over fewer days when
    /// the history is younger.
    func dailyAverage(_ today: FocusDay, over length: Int = 30) -> TimeInterval {
        guard let firstDay, firstDay <= today else { return 0 }
        let start = today.adding(days: -(length - 1), calendar: calendar)
        let from = max(start, firstDay)
        let count = from.days(to: today, calendar: calendar) + 1
        return seconds(from: from, through: today) / Double(count)
    }

    /// Days with at least five minutes of focus.
    var activeDays: Int { days.values.filter { $0.seconds >= Self.minimumSeconds }.count }

    // MARK: - Tasks

    /// Tasks by focused time in a period, most first.
    func tasks(from first: FocusDay, through last: FocusDay) -> [FocusTaskTotal] {
        var totals: [String: (sessions: Int, seconds: TimeInterval)] = [:]
        for session in sessions {
            let day = day(of: session)
            guard day >= first && day <= last else { continue }
            totals[session.task, default: (0, 0)].sessions += 1
            totals[session.task, default: (0, 0)].seconds += session.focusedSeconds
        }
        return totals.map { FocusTaskTotal(task: $0.key, sessions: $0.value.sessions, seconds: $0.value.seconds) }
            .sorted { $0.seconds != $1.seconds ? $0.seconds > $1.seconds : $0.task < $1.task }
    }

    enum Period: Sendable {
        case week, month, year
    }

    /// The calendar week, month or year that `today` is in, up to today.
    func range(_ period: Period, _ today: FocusDay) -> (first: FocusDay, last: FocusDay) {
        switch period {
        case .week: (week(containing: today)[0], today)
        case .month: (FocusDay(year: today.year, month: today.month, day: 1), today)
        case .year: (FocusDay(year: today.year, month: 1, day: 1), today)
        }
    }

    // MARK: - Streaks

    func isStreakDay(_ day: FocusDay, _ rule: FocusStreakRule) -> Bool {
        rule.weekdays.contains(day.weekday(calendar: calendar)) && total(on: day).seconds >= rule.threshold
    }

    /// Streak days in a row up to today. Days that aren't selected are skipped, and today
    /// only adds: it can't break the streak until it is over.
    func currentStreak(_ today: FocusDay, _ rule: FocusStreakRule) -> Int {
        guard let firstDay, !rule.weekdays.isEmpty else { return 0 }
        var streak = isStreakDay(today, rule) ? 1 : 0
        var day = today.adding(days: -1, calendar: calendar)
        while day >= firstDay {
            if rule.weekdays.contains(day.weekday(calendar: calendar)) {
                guard isStreakDay(day, rule) else { break }
                streak += 1
            }
            day = day.adding(days: -1, calendar: calendar)
        }
        return streak
    }

    /// The longest run of streak days, today included when it already counts.
    func longestStreak(_ today: FocusDay, _ rule: FocusStreakRule) -> Int {
        guard var day = firstDay, !rule.weekdays.isEmpty else { return 0 }
        var longest = 0
        var run = 0
        while day <= today {
            if rule.weekdays.contains(day.weekday(calendar: calendar)) {
                if isStreakDay(day, rule) {
                    run += 1
                    longest = max(longest, run)
                } else if day != today {
                    run = 0
                }
            }
            day = day.adding(days: 1, calendar: calendar)
        }
        return longest
    }

    // MARK: - Heatmap

    /// 0 for no focus, 1–3 on the way to the goal (or 25 minutes without one), 4 at or above it.
    func level(_ day: FocusDay, threshold: TimeInterval) -> Int {
        let seconds = total(on: day).seconds
        guard seconds > 0, threshold > 0 else { return 0 }
        switch seconds / threshold {
        case 1...: return 4
        case (2.0 / 3)...: return 3
        case (1.0 / 3)...: return 2
        default: return 1
        }
    }

    /// Where a month starts in the heatmap: the index of the first column whose Monday is in
    /// a new month, with that month (1–12). The first column only counts when it starts a month,
    /// so a label never sits over a half month at the left edge.
    func monthStarts(_ weeks: [[FocusDay]]) -> [(column: Int, month: Int)] {
        var result: [(column: Int, month: Int)] = []
        for (index, week) in weeks.enumerated() {
            guard let monday = week.first else { continue }
            let previous = index > 0 ? weeks[index - 1].first?.month : nil
            if previous.map({ $0 != monday.month }) ?? (monday.day <= 7) {
                result.append((index, monday.month))
            }
        }
        return result
    }

    /// Columns of Monday-to-Sunday weeks, oldest first, the last one holding today.
    func heatmapWeeks(_ today: FocusDay, count: Int = 52) -> [[FocusDay]] {
        let monday = week(containing: today)[0]
        return (0..<count).reversed().map { back in
            week(containing: monday.adding(days: -7 * back, calendar: calendar))
        }
    }

    // MARK: - Goal

    /// Once there are seven active days, the daily average of the active days in the last
    /// 30, rounded to a quarter of an hour: "You average 1h 15m. Set a goal?"
    func suggestedGoal(_ today: FocusDay) -> TimeInterval? {
        guard activeDays >= 7 else { return nil }
        let start = today.adding(days: -29, calendar: calendar)
        let recent = days.filter { $0.key >= start && $0.key <= today && $0.value.seconds >= Self.minimumSeconds }
        guard !recent.isEmpty else { return nil }
        let average = recent.values.reduce(0) { $0 + $1.seconds } / Double(recent.count)
        let quarter: TimeInterval = 15 * 60
        return max(quarter, (average / quarter).rounded() * quarter)
    }
}

/// The history on disk: `~/Library/Application Support/wisp/focus-history.json`, readable
/// only by the user (0600), written atomically. It holds the sessions; the totals per day
/// are built from them once, when the file is read, and kept up to date in memory.
enum FocusHistoryFile {
    private struct Contents: Codable {
        var version = 1
        var sessions: [FocusSession]
    }

    static var standard: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/wisp/focus-history.json")
    }

    /// What reading gives when the file isn't there or isn't what it should be: sessions
    /// are read one by one, and any that can't be (a newer version wrote it, the file got
    /// damaged) are skipped.
    private struct Lenient: Decodable {
        let sessions: [FocusSession]
        let skipped: Int

        private struct Skip: Decodable {}
        private enum CodingKeys: String, CodingKey { case sessions }

        init(from decoder: any Decoder) throws {
            var list = try decoder.container(keyedBy: CodingKeys.self).nestedUnkeyedContainer(forKey: .sessions)
            var sessions: [FocusSession] = []
            var skipped = 0
            while !list.isAtEnd {
                if let session = try? list.decode(FocusSession.self) {
                    sessions.append(session)
                } else {
                    _ = try list.decode(Skip.self)
                    skipped += 1
                }
            }
            self.sessions = sessions
            self.skipped = skipped
        }
    }

    /// Reads the history. When the file exists but can't be read in full, it is first moved
    /// aside (`focus-history-unreadable-20261201-221500.json`), so the next save can't
    /// overwrite sessions that are only unreadable for now; what could be read is written
    /// back at once.
    static func load(from url: URL, calendar: Calendar, now: Date = .now) -> FocusHistory {
        guard FileManager.default.fileExists(atPath: url.path) else { return FocusHistory(calendar: calendar) }
        let contents = (try? Data(contentsOf: url)).flatMap { try? decoder.decode(Lenient.self, from: $0) }
        let history = FocusHistory(sessions: contents?.sessions ?? [], calendar: calendar)
        if contents == nil || contents?.skipped ?? 0 > 0 {
            setAside(url, now: now)
            // What could be read goes straight back, so it doesn't depend on a next save.
            if !history.sessions.isEmpty, let data = try? data(history) { try? write(data, to: url) }
        }
        return history
    }

    private static func setAside(_ url: URL, now: Date) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: now)
        let name = url.deletingPathExtension().lastPathComponent
        var target = url.deletingLastPathComponent().appendingPathComponent("\(name)-unreadable-\(stamp).json")
        if FileManager.default.fileExists(atPath: target.path) {
            target = target.deletingPathExtension().appendingPathExtension("\(UUID().uuidString).json")
        }
        try? FileManager.default.moveItem(at: url, to: target)
    }

    static func data(_ history: FocusHistory) throws -> Data {
        try encoder.encode(Contents(sessions: history.sessions))
    }

    /// Writes to a 0600 file next to the target and moves it into place, so the history is
    /// never half written or readable by others, not even for a moment.
    static func write(_ data: Data, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard manager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            if manager.fileExists(atPath: url.path) {
                _ = try manager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try manager.moveItem(at: temporary, to: url)
            }
        } catch {
            try? manager.removeItem(at: temporary)
            throw error
        }
    }

    static func remove(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
