import Foundation

/// What the Focus tile on Home shows, worked out from the history.
struct FocusHomeSummary: Equatable, Sendable {
    struct Bar: Equatable, Sendable {
        let day: FocusDay
        let seconds: TimeInterval
        let letter: String
        let isToday: Bool
        let isFuture: Bool
    }

    let today: TimeInterval
    let weekTotal: TimeInterval
    let goal: TimeInterval?
    let streak: Int
    let bars: [Bar]
    /// What a full-height bar stands for.
    let scale: TimeInterval

    init(history: FocusHistory, rule: FocusStreakRule, now: Date) {
        let day = FocusDay(now, calendar: history.calendar)
        let week = history.week(containing: day)
        let symbols = history.calendar.veryShortStandaloneWeekdaySymbols
        today = history.total(on: day).seconds
        weekTotal = history.weekTotal(day)
        goal = rule.goal
        streak = history.currentStreak(day, rule)
        scale = history.barScale(week: week, goal: rule.goal)
        bars = week.map { other in
            let index = other.weekday(calendar: history.calendar) - 1
            return Bar(
                day: other, seconds: history.total(on: other).seconds,
                letter: symbols.indices.contains(index) ? symbols[index] : "", isToday: other == day, isFuture: other > day)
        }
    }

    /// How much of the goal is done, 0 to 1; nil without a goal.
    var goalShare: Double? {
        guard let goal, goal > 0 else { return nil }
        return min(1, today / goal)
    }
}
