import Foundation

/// How focus time reads in the notch: "50m", "1h 05m", "+1h 05m vs last week".
enum FocusTime {
    static func text(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded(.down))
        guard minutes >= 60 else { return String(localized: "\(minutes)m") }
        let rest = String(format: "%02d", minutes % 60)
        return String(localized: "\(minutes / 60)h \(rest)m")
    }

    /// A goal: "2h", "1h 30m".
    static func goal(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 && minutes % 60 == 0 ? String(localized: "\(minutes / 60)h") : text(seconds)
    }

    /// Against last week, without colour: "+1h 05m vs last week".
    static func difference(_ seconds: TimeInterval) -> String {
        if abs(seconds) < 60 { return String(localized: "Same as last week") }
        let sign = seconds > 0 ? "+" : "−"
        return String(localized: "\(sign)\(text(abs(seconds))) vs last week")
    }

    /// "+1h 05m", "−20m", "±0m".
    static func signed(_ seconds: TimeInterval) -> String {
        if abs(seconds) < 60 { return "±0m" }
        return (seconds > 0 ? "+" : "−") + text(abs(seconds))
    }

    /// The streak days: "Mon–Fri", "Every day", or a list ("Mon, Wed, Fri"), Monday first.
    static func weekdays(_ days: Set<Int>, calendar: Calendar, locale: Locale = .current) -> String {
        if days.count == 7 { return String(localized: "Every day") }
        if days.isEmpty { return String(localized: "No days") }
        var named = calendar
        named.locale = locale
        let names = named.shortStandaloneWeekdaySymbols
        if days == FocusStreakRule.defaultWeekdays { return "\(names[1])–\(names[5])" }
        return [2, 3, 4, 5, 6, 7, 1].filter(days.contains).map { names[$0 - 1] }.joined(separator: ", ")
    }

    /// "Tue 1 Dec": a day in the history.
    static func shortDate(_ day: FocusDay, calendar: Calendar, locale: Locale = .current) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        return day.noon(in: calendar).formatted(style)
    }

    /// "Today", "Yesterday", or the weekday ("Monday").
    static func dayName(_ day: FocusDay, today: FocusDay, calendar: Calendar, locale: Locale = .current) -> String {
        if day == today { return String(localized: "Today") }
        if day == today.adding(days: -1, calendar: calendar) { return String(localized: "Yesterday") }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)
        return day.noon(in: calendar).formatted(style)
    }
}
