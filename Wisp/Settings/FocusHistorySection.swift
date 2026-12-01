import SwiftUI

/// Settings → Focus → History (board 18): four numbers, a year of days, the tasks of a
/// week, month or year, and the sessions of the chosen day. Everything is worked out
/// from the history when the page draws; nothing ticks.
struct FocusHistorySection: View {
    @ObservedObject var focus: FocusStore
    @ObservedObject var navigation: SettingsNavigation
    @ObservedObject private var prefs = Preferences.shared
    @State private var period: FocusHistory.Period = .week

    var body: some View {
        let history = focus.history
        let calendar = history.calendar
        let today = FocusDay(.now, calendar: calendar)
        let day = min(navigation.focusDay ?? today, today)
        let accent = prefs.accent.color
        VStack(alignment: .leading, spacing: 12) {
            stats(history, today: today)
            FocusHeatmap(
                history: history, today: today, selected: day, threshold: focus.streakRule.threshold,
                hasGoal: focus.dailyGoal != nil, accent: accent
            ) { navigation.focusDay = $0 }
            .historyCard()
            HStack(alignment: .top, spacing: 12) {
                TasksCard(history: history, today: today, period: $period, accent: accent)
                    .historyCard()
                DaySessionsCard(focus: focus, history: history, day: day)
                    .historyCard()
            }
        }
    }

    private func stats(_ history: FocusHistory, today: FocusDay) -> some View {
        let rule = focus.streakRule
        let days = FocusTime.weekdays(rule.weekdays, calendar: history.calendar)
        let monday = history.week(containing: today)[0]
        let hasEarlierWeek = history.firstDay.map { $0 < monday } ?? false
        return HStack(alignment: .top, spacing: 12) {
            StatCard(
                title: String(localized: "This week"), value: FocusTime.text(history.weekTotal(today)),
                detail: hasEarlierWeek ? FocusTime.difference(history.weekDifference(today)) : String(localized: "So far"))
            StatCard(
                title: String(localized: "Daily average"), value: FocusTime.text(history.dailyAverage(today)),
                detail: String(localized: "last 30 days"))
            StatCard(
                title: String(localized: "Current streak"), value: Self.days(history.currentStreak(today, rule)),
                detail: rule.goal.map { String(localized: "goal \(FocusTime.goal($0)) · \(days)") }
                    ?? String(localized: "25m a day · \(days)"))
            StatCard(
                title: String(localized: "Longest streak"), value: Self.days(history.longestStreak(today, rule)),
                detail: String(localized: "\(history.activeDays) active days"))
        }
    }

    private static func days(_ count: Int) -> String { String(localized: "\(count) days") }
}

// MARK: - Numbers

private struct StatCard: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .historyCard()
    }
}

// MARK: - Heatmap

/// 52 weeks, Monday at the top, a column per week; five shades of the accent colour from
/// nothing to the goal (25 minutes without one). A click chooses the day.
private struct FocusHeatmap: View {
    let history: FocusHistory
    let today: FocusDay
    let selected: FocusDay
    let threshold: TimeInterval
    let hasGoal: Bool
    let accent: Color
    let select: (FocusDay) -> Void

    private let gap: CGFloat = 2
    private let labelWidth: CGFloat = 14
    private let monthHeight: CGFloat = 14

    private func color(_ level: Int) -> Color {
        switch level {
        case 0: Theme.control
        case 1: accent.opacity(0.3)
        case 2: accent.opacity(0.5)
        case 3: accent.opacity(0.75)
        default: accent
        }
    }

    var body: some View {
        let weeks = history.heatmapWeeks(today)
        let calendar = history.calendar
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let cell = max(4, (geo.size.width - labelWidth - gap * CGFloat(weeks.count - 1)) / CGFloat(weeks.count))
                let step = cell + gap
                VStack(alignment: .leading, spacing: 4) {
                    ZStack(alignment: .topLeading) {
                        ForEach(history.monthStarts(weeks), id: \.column) { start in
                            Text(verbatim: calendar.shortStandaloneMonthSymbols[start.month - 1])
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize()
                                .offset(x: labelWidth + CGFloat(start.column) * step)
                        }
                    }
                    .frame(height: monthHeight, alignment: .topLeading)
                    HStack(alignment: .top, spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(0..<7, id: \.self) { row in
                                Text(verbatim: row % 2 == 0 && row < 6 ? letter(row, calendar) : "")
                                    .font(.system(size: 9))
                                    .foregroundStyle(Theme.textFaint)
                                    .frame(width: labelWidth, height: step, alignment: .leading)
                            }
                        }
                        grid(weeks, cell: cell, step: step)
                    }
                }
            }
            .frame(height: monthHeight + 4 + 7 * gridStep)

            HStack(spacing: 8) {
                let total = history.total(on: selected)
                Text(
                    verbatim: [
                        FocusTime.shortDate(selected, calendar: calendar), FocusTime.text(total.seconds),
                        String(localized: "\(total.sessions) sessions"),
                    ].joined(separator: " · ")
                )
                .font(.system(size: 12.5))
                Spacer(minLength: 8)
                legend
            }
        }
        .padding(14)
    }

    /// The step used for the height: the grid is never wider than the card allows.
    private var gridStep: CGFloat { 9 }

    private func letter(_ row: Int, _ calendar: Calendar) -> String {
        // Row 0 is Monday.
        calendar.veryShortStandaloneWeekdaySymbols[(row + 1) % 7]
    }

    private func grid(_ weeks: [[FocusDay]], cell: CGFloat, step: CGFloat) -> some View {
        Canvas { context, _ in
            for (column, week) in weeks.enumerated() {
                for (row, day) in week.enumerated() where day <= today {
                    let rect = CGRect(x: CGFloat(column) * step, y: CGFloat(row) * step, width: cell, height: cell)
                    let shape = Path(roundedRect: rect, cornerRadius: 1.5)
                    context.fill(shape, with: .color(color(history.level(day, threshold: threshold))))
                    if day == selected {
                        context.stroke(
                            Path(roundedRect: rect.insetBy(dx: -1, dy: -1), cornerRadius: 2.5), with: .color(.white),
                            lineWidth: 1.2)
                    }
                }
            }
        }
        .frame(width: CGFloat(weeks.count) * step, height: 7 * step, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture().onEnded { tap in
                let column = Int(tap.location.x / step)
                let row = Int(tap.location.y / step)
                guard weeks.indices.contains(column), (0..<7).contains(row) else { return }
                let day = weeks[column][row]
                if day <= today { select(day) }
            }
        )
        .accessibilityLabel(Text("Focus per day, the last 52 weeks"))
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Less")
            ForEach(1...4, id: \.self) { level in
                RoundedRectangle(cornerRadius: 1.5).fill(color(level)).frame(width: 8, height: 8)
            }
            Text(hasGoal ? String(localized: "Goal") : FocusTime.text(FocusStreakRule.goallessMinimum))
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.textSecondary)
    }
}

// MARK: - Tasks

private struct TasksCard: View {
    let history: FocusHistory
    let today: FocusDay
    @Binding var period: FocusHistory.Period
    let accent: Color

    var body: some View {
        let range = history.range(period, today)
        let tasks = history.tasks(from: range.first, through: range.last)
        let top = tasks.first?.seconds ?? 0
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Tasks").font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 8)
                SegmentedControl(
                    selection: $period, values: [.week, .month, .year],
                    title: { period in
                        switch period {
                        case .week: String(localized: "Week")
                        case .month: String(localized: "Month")
                        case .year: String(localized: "Year")
                        }
                    }, height: 26, fontSize: 12)
            }
            if tasks.isEmpty {
                Text("No focus in this period")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 4)
            }
            ForEach(tasks, id: \.task) { task in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: task.task).font(.system(size: 13)).lineLimit(1)
                        Spacer(minLength: 6)
                        Text("\(task.sessions) sessions")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize()
                        Text(verbatim: FocusTime.text(task.seconds))
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .frame(minWidth: 48, alignment: .trailing)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.control)
                            Capsule().fill(accent).frame(width: max(3, geo.size.width * (top > 0 ? task.seconds / top : 0)))
                        }
                    }
                    .frame(height: 3)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }
}

// MARK: - The chosen day

private struct DaySessionsCard: View {
    let focus: FocusStore
    let history: FocusHistory
    let day: FocusDay

    var body: some View {
        let sessions = history.sessions(on: day)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: FocusTime.shortDate(day, calendar: history.calendar))
                    .font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 8)
                if !sessions.isEmpty {
                    Text(verbatim: FocusTime.text(history.total(on: day).seconds))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
            }
            .padding(.bottom, 8)
            if sessions.isEmpty {
                Text("No focus this day")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 4)
            }
            ForEach(sessions) { session in
                Rectangle().fill(Theme.cardBorder).frame(height: 1)
                SessionRow(session: session, focus: focus)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }
}

/// "wisp 25m ···" with "09:10–09:35" below the task; stopped early reads "18 of 25m", muted. ··· changes the
/// task or deletes the session.
private struct SessionRow: View {
    let session: FocusSession
    let focus: FocusStore
    @State private var editing = false
    @State private var confirmingDelete = false

    var body: some View {
        let focused = FocusTime.text(session.focusedSeconds)
        HStack(spacing: 10) {
            // The task gets the width; the times sit below it.
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: session.task)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .help(session.task)
                Text(verbatim: "\(session.start.clockTime)–\(session.shownEnd.clockTime)")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 6)
            Group {
                if session.finished {
                    Text(verbatim: focused)
                } else {
                    Text("\(Int(session.focusedSeconds / 60)) of \(FocusTime.text(session.plannedSeconds))")
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .font(.system(size: 13))
            .monospacedDigit()
            .fixedSize()
            Menu {
                Button("Change task…") { editing = true }
                Button("Delete", role: .destructive) { confirmingDelete = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            // A borderless menu takes the accent colour otherwise.
            .tint(Theme.textSecondary)
            .fixedSize()
            .help("More")
            .popover(isPresented: $editing, arrowEdge: .bottom) {
                ChangeTaskForm(session: session) { task, always in
                    focus.changeTask(of: session.id, to: task, always: always)
                    editing = false
                } cancel: {
                    editing = false
                }
            }
        }
        .frame(minHeight: 40)
        .confirmationDialog(String(localized: "Delete this session?"), isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { focus.deleteSession(session.id) }
        } message: {
            Text("Its time comes off the day's total. This can't be undone.")
        }
    }
}

/// The task field, and for a session that came from an app, whether the new task becomes
/// the rule for that app (and project) too.
private struct ChangeTaskForm: View {
    let session: FocusSession
    let save: (_ task: String, _ always: Bool) -> Void
    let cancel: () -> Void
    @State private var task = ""
    @State private var always = false
    @FocusState private var fieldFocused: Bool

    private var canSave: Bool {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && (trimmed != session.task || always)
    }

    /// "Xcode · wisp", "Pages".
    private var target: String? {
        guard session.ruleKey != nil else { return nil }
        let app = session.app ?? String(localized: "this app")
        return session.project.map { "\(app) · \($0)" } ?? app
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Change task").font(.system(size: 13, weight: .semibold))
            TextField("Task", text: $task)
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit { if canSave { save(task, always) } }
            if let target {
                Toggle(String(localized: "Always for \(target)"), isOn: $always)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12.5))
                    .help("Also saves it as a task rule in Setup")
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: cancel)
                    .buttonStyle(.settings)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save(task, always) }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(!canSave)
            }
        }
        .padding(14)
        .frame(width: 280)
        .onAppear {
            task = session.task
            fieldFocused = true
        }
    }
}

// MARK: - Shared

extension View {
    /// The flat card of Settings: `card` with a hairline border.
    fileprivate func historyCard() -> some View {
        background(RoundedRectangle(cornerRadius: Theme.cardCorner).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Theme.cardBorder, lineWidth: 1))
    }
}
