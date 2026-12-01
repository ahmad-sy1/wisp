import Foundation

/// One focus session as it is kept in the history (Settings → Focus → History).
struct FocusSession: Codable, Equatable, Identifiable, Sendable {
    /// Where the task came from, for the icon next to it.
    enum Source: String, Codable, Sendable {
        /// The calendar event that was on.
        case calendar
        /// The app in front.
        case app
        /// The app in front and its Claude Code project.
        case project
        /// Typed by the user.
        case manual
    }

    let id: UUID
    let start: Date
    /// When it finished or was stopped; missing in sessions kept before this was added.
    let end: Date?
    /// The duration that was chosen (25, 50 or 90 minutes).
    let plannedSeconds: TimeInterval
    /// Time actually focused: pauses don't count.
    var focusedSeconds: TimeInterval
    var task: String
    var source: Source
    /// The app's name and Claude Code project, when the task came from them.
    var app: String?
    var project: String?
    /// The key the task rules use ("com.jetbrains.intellij|wisp"), so a change of task
    /// can also become a rule.
    var ruleKey: String?
    /// False when the session was stopped before its end.
    let finished: Bool
    let doNotDisturb: Bool

    init(
        id: UUID = UUID(), start: Date, end: Date? = nil, plannedSeconds: TimeInterval, focusedSeconds: TimeInterval, task: String,
        source: Source, app: String? = nil, project: String? = nil, ruleKey: String? = nil, finished: Bool,
        doNotDisturb: Bool
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.plannedSeconds = plannedSeconds
        self.focusedSeconds = focusedSeconds
        self.task = task
        self.source = source
        self.app = app
        self.project = project
        self.ruleKey = ruleKey
        self.finished = finished
        self.doNotDisturb = doNotDisturb
    }

    /// The end, or for an older session its start plus the time focused.
    var shownEnd: Date { end ?? start.addingTimeInterval(focusedSeconds) }
}

/// A calendar day, independent of the time zone it is looked at in later. A session
/// belongs to the day it started, also when it runs past midnight.
struct FocusDay: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 0, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Noon on that day: safe for adding days across a daylight saving change.
    func noon(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    func adding(days: Int, calendar: Calendar) -> FocusDay {
        FocusDay(calendar.date(byAdding: .day, value: days, to: noon(in: calendar)) ?? noon(in: calendar), calendar: calendar)
    }

    /// 1 is Sunday … 7 is Saturday, as `Calendar` counts.
    func weekday(calendar: Calendar) -> Int {
        calendar.component(.weekday, from: noon(in: calendar))
    }

    /// Whole days from `self` to `other` (negative when `other` is earlier).
    func days(to other: FocusDay, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: noon(in: calendar), to: other.noon(in: calendar)).day ?? 0
    }

    static func < (a: FocusDay, b: FocusDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// "2026-12-01".
    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let day = FocusDay(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a day: \(text)"))
        }
        self = day
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
