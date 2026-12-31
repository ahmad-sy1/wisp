import Foundation

/// How a day's bar looks, the same in the Week page and in the Focus tile on Home.
enum FocusBars {
    /// A day without focus still shows a sliver, so it reads as a bar and not as to come; any
    /// focus at all is taller than that.
    static func height(_ seconds: TimeInterval, scale: TimeInterval, area: CGFloat) -> CGFloat {
        guard seconds > 0, scale > 0 else { return 3 }
        return max(6, area * seconds / scale)
    }

    /// "M" for a Monday.
    static func letter(_ day: FocusDay, calendar: Calendar) -> String {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let index = day.weekday(calendar: calendar) - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }
}
