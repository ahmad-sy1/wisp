import Foundation

/// When this morning's recovery shows on the closed notch: from the time set in Settings until
/// noon, and only a score that came in today, so yesterday's never passes for this morning's.
struct WhoopMorning: Equatable, Sendable {
    static let defaultStart = 7 * 60
    /// 05:00 to 11:00, every half hour.
    static let starts = Array(stride(from: 5 * 60, through: 11 * 60, by: 30))
    private static let endHour = 12

    /// Minutes after midnight.
    var start = defaultStart

    func isMorning(_ now: Date, calendar: Calendar) -> Bool {
        guard let (from, until) = hours(of: now, calendar: calendar) else { return false }
        return from <= now && now < until
    }

    /// Today's score while it is morning; nil before, after, or without a score of today.
    func recovery(_ today: WhoopToday?, now: Date, calendar: Calendar) -> WhoopToday.Recovery? {
        guard isMorning(now, calendar: calendar), let recovery = today?.recovery, let scored = recovery.scoredAt,
            calendar.isDate(scored, inSameDayAs: now)
        else { return nil }
        return recovery
    }

    /// What to do with this morning's score.
    struct Notice: Equatable, Sendable {
        /// On the closed notch: until you have seen it.
        var shown: WhoopToday.Recovery?
        /// You are looking at wisp and the score is in, so it counts as seen from now on.
        var isSeenNow = false
        /// The first time this morning's score is in.
        var announced: WhoopToday.Recovery?
    }

    /// `isReading`: you have wisp open. A score that comes in then is seen too, not only one
    /// that was there when you opened it.
    func notice(
        _ today: WhoopToday?, seenAt: Date?, announcedAt: Date?, isReading: Bool, now: Date, calendar: Calendar
    ) -> Notice {
        guard let recovery = recovery(today, now: now, calendar: calendar) else { return Notice() }
        func isToday(_ date: Date?) -> Bool { date.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
        let seen = isToday(seenAt)
        return Notice(
            shown: seen || isReading ? nil : recovery, isSeenNow: isReading && !seen,
            announced: isToday(announcedAt) ? nil : recovery)
    }

    /// The next moment the answer can change by itself: the start or the end of a morning.
    func nextChange(after now: Date, calendar: Calendar) -> Date? {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)
        return [now, tomorrow].compactMap { $0 }
            .compactMap { hours(of: $0, calendar: calendar) }
            .flatMap { [$0.from, $0.until] }
            .first { $0 > now }
    }

    private func hours(of day: Date, calendar: Calendar) -> (from: Date, until: Date)? {
        guard let from = calendar.date(bySettingHour: start / 60, minute: start % 60, second: 0, of: day),
            let until = calendar.date(bySettingHour: Self.endHour, minute: 0, second: 0, of: day)
        else { return nil }
        return (from, until)
    }
}
