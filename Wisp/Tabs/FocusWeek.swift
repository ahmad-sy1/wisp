import SwiftUI

/// The Focus tab's Week page (board 4.1): this week's bars on the left, the chosen day's
/// tasks on the right. Nothing ticks: "today" is worked out when the page draws, so it
/// opens on the right day without anything running at midnight.
struct FocusWeekPage: View {
    @ObservedObject var focus: FocusStore
    let openSettings: () -> Void
    @ObservedObject private var prefs = Preferences.shared
    /// The chosen day; today until a bar is clicked.
    @State private var selected: FocusDay?

    var body: some View {
        let history = focus.history
        let today = FocusDay(.now, calendar: history.calendar)
        let day = selected ?? today
        HStack(spacing: 10) {
            Card {
                WeekCard(history: history, today: today, selected: day, goal: focus.dailyGoal, accent: prefs.accent.color) {
                    selected = $0
                }
            }
            .frame(width: 340)
            Card {
                DayCard(history: history, day: day, today: today, accent: prefs.accent.color) {
                    SettingsNavigation.shared.page = .focus
                    openSettings()
                }
            }
        }
    }
}

// MARK: - This week

private struct WeekCard: View {
    let history: FocusHistory
    let today: FocusDay
    let selected: FocusDay
    let goal: TimeInterval?
    let accent: Color
    let select: (FocusDay) -> Void

    var body: some View {
        let week = history.week(containing: today)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("This week")
                Text(verbatim: FocusTime.text(history.weekTotal(today)))
                    .monospacedDigit()
                Spacer(minLength: 8)
                if let first = history.firstDay, first < week[0] {
                    let difference = history.weekDifference(today)
                    // Without the words when they don't fit (Dutch is longer).
                    ViewThatFits(in: .horizontal) {
                        Text(FocusTime.difference(difference))
                        Text(verbatim: FocusTime.signed(difference))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .help(FocusTime.difference(difference))
                }
            }
            .font(.system(size: 15, weight: .semibold))
            WeekBars(
                history: history, week: week, today: today, selected: selected, goal: goal, accent: accent, select: select)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Seven bars, Monday to Sunday, scaled to the highest day or the goal. The chosen day is
/// in the accent colour, coming days are a dot, and a dashed line marks the goal.
private struct WeekBars: View {
    let history: FocusHistory
    let week: [FocusDay]
    let today: FocusDay
    let selected: FocusDay
    let goal: TimeInterval?
    let accent: Color
    let select: (FocusDay) -> Void

    private let labelHeight: CGFloat = 18
    private let barWidth: CGFloat = 26
    /// Room for "1h 30m" at the end of the goal line.
    private let goalLabelWidth: CGFloat = 44

    var body: some View {
        let scale = history.barScale(week: week, goal: goal)
        GeometryReader { geo in
            let barArea = max(0, geo.size.height - labelHeight - 4)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { day in
                        column(day, scale: scale, barArea: barArea)
                    }
                }
                .padding(.trailing, goal == nil ? 0 : goalLabelWidth)
                if let goal, scale > 0 {
                    goalLine(goal, y: barArea * (1 - goal / scale), width: geo.size.width)
                }
            }
        }
    }

    private func column(_ day: FocusDay, scale: TimeInterval, barArea: CGFloat) -> some View {
        let seconds = history.total(on: day).seconds
        let isSelected = day == selected
        let isFuture = day > today
        return Button {
            select(day)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .bottom) {
                    Color.clear
                    if isFuture {
                        Circle().fill(Theme.textFaint).frame(width: 4, height: 4).padding(.bottom, 2)
                    } else {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? accent : Theme.trackOff)
                            .frame(width: barWidth, height: barHeight(seconds, scale: scale, area: barArea))
                    }
                }
                .frame(height: barArea)
                Text(verbatim: weekdayLetter(day))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                    .frame(height: labelHeight)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .help(
            Text(
                verbatim: isFuture
                    ? "" : "\(FocusTime.dayName(day, today: today, calendar: history.calendar)) · \(FocusTime.text(seconds))"))
    }

    /// A day without focus still shows a sliver, so it reads as a bar and not as to come.
    private func barHeight(_ seconds: TimeInterval, scale: TimeInterval, area: CGFloat) -> CGFloat {
        guard seconds > 0, scale > 0 else { return 3 }
        return max(6, area * seconds / scale)
    }

    private func goalLine(_ goal: TimeInterval, y: CGFloat, width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: width - goalLabelWidth - 4, y: 0))
            }
            .stroke(Theme.textFaint, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .frame(width: width - goalLabelWidth, height: 1, alignment: .leading)
            Text(verbatim: FocusTime.goal(goal))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: goalLabelWidth, alignment: .trailing)
        }
        .frame(width: width, height: 12, alignment: .leading)
        .offset(y: y - 6)
        .allowsHitTesting(false)
    }

    private func weekdayLetter(_ day: FocusDay) -> String {
        let symbols = history.calendar.veryShortStandaloneWeekdaySymbols
        let index = day.weekday(calendar: history.calendar) - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }
}

// MARK: - The chosen day

private struct DayCard: View {
    let history: FocusHistory
    let day: FocusDay
    let today: FocusDay
    let accent: Color
    let seeHistory: () -> Void

    var body: some View {
        let tasks = history.tasks(from: day, through: day)
        let sources = Dictionary(history.sessions(on: day).map { ($0.task, $0.source) }) { _, last in last }
        let longest = tasks.first?.seconds ?? 0
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: FocusTime.dayName(day, today: today, calendar: history.calendar))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if !tasks.isEmpty {
                    Text(verbatim: FocusTime.text(history.total(on: day).seconds)).monospacedDigit()
                }
            }
            .font(.system(size: 15, weight: .semibold))

            if tasks.isEmpty {
                Text("No focus this day")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(tasks, id: \.task) { task in
                            TaskShareRow(
                                task: task, source: sources[task.task] ?? .manual,
                                share: longest > 0 ? task.seconds / longest : 0, accent: accent)
                        }
                    }
                }
                .scrollIndicators(.never)
            }

            Button(action: seeHistory) {
                Text("See history ›")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// "▢ Figma 12m" with a bar for its share of the day, against the day's biggest task.
private struct TaskShareRow: View {
    let task: FocusTaskTotal
    let source: FocusSession.Source
    let share: Double
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: FocusTime.symbol(source))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 14)
                Text(verbatim: task.task)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(verbatim: FocusTime.text(task.seconds))
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.control)
                    Capsule().fill(accent).frame(width: max(3, geo.size.width * share))
                }
            }
            .frame(height: 3)
        }
    }
}

// MARK: - Shared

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

    /// "Today", "Yesterday", or the weekday ("Monday").
    static func dayName(_ day: FocusDay, today: FocusDay, calendar: Calendar) -> String {
        if day == today { return String(localized: "Today") }
        if day == today.adding(days: -1, calendar: calendar) { return String(localized: "Yesterday") }
        return day.noon(in: calendar).formatted(.dateTime.weekday(.wide))
    }

    static func symbol(_ source: FocusSession.Source) -> String {
        switch source {
        case .calendar: "calendar"
        case .project: "terminal"
        case .app: "app"
        case .manual: "pencil"
        }
    }
}
