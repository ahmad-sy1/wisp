import SwiftUI

/// Settings → Focus → Setup (board 18.1): the daily goal, the one-time suggestion of one,
/// and the weekdays a streak counts on.
struct FocusGoalGroup: View {
    @ObservedObject var focus: FocusStore
    @ObservedObject private var prefs = Preferences.shared
    /// *Custom* was chosen: keeps the stepper while it passes a whole hour.
    @State private var custom = false

    private enum Choice: Hashable, CaseIterable {
        case off, one, two, three, four, custom

        var minutes: Int? {
            switch self {
            case .off: 0
            case .one: 60
            case .two: 120
            case .three: 180
            case .four: 240
            case .custom: nil
            }
        }

        var title: String {
            switch self {
            case .off: String(localized: "Off")
            case .custom: String(localized: "Custom")
            default: FocusTime.goal(TimeInterval((minutes ?? 0) * 60))
            }
        }

        static func of(_ minutes: Int) -> Choice {
            allCases.first { $0.minutes == minutes } ?? .custom
        }
    }

    private var choice: Binding<Choice> {
        Binding(
            get: { custom ? .custom : Choice.of(focus.dailyGoalMinutes) },
            set: { new in
                if let minutes = new.minutes {
                    custom = false
                    focus.dailyGoalMinutes = minutes
                } else {
                    custom = true
                    // From Off or a whole hour: start in between.
                    if Choice.of(focus.dailyGoalMinutes) != .custom { focus.dailyGoalMinutes = 90 }
                }
            })
    }

    var body: some View {
        SettingsGroup(header: String(localized: "Goal and streak")) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text("Daily goal").font(.system(size: 13))
                    Spacer(minLength: 12)
                    SegmentedControl(selection: choice, values: Choice.allCases, title: { $0.title })
                }
                explanation(
                    String(
                        localized:
                            "Counted in focused minutes, pauses excluded. Sessions under 5 minutes are ignored. Stopped-early sessions count for the time they ran."
                    ))
            }
            .padding(15)

            if custom {
                SettingsRow(String(localized: "Custom goal")) {
                    Stepper(value: $focus.dailyGoalMinutes, in: 15...720, step: 15) {
                        Text(verbatim: FocusTime.goal(TimeInterval(focus.dailyGoalMinutes * 60)))
                            .font(.system(size: 13))
                            .monospacedDigit()
                    }
                }
            }

            if let suggestion = focus.goalSuggestion() {
                let text = FocusTime.goal(suggestion)
                SettingsRow(String(localized: "You average \(text). Set a goal?")) {
                    HStack(spacing: 8) {
                        Button("Not now") { focus.goalOffered = true }
                            .buttonStyle(.settings)
                        Button("Set \(text)") { focus.dailyGoalMinutes = Int(suggestion / 60) }
                            .buttonStyle(AccentButtonStyle())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text("Count streak on").font(.system(size: 13))
                    Spacer(minLength: 12)
                    WeekdayToggles(days: $focus.streakWeekdays, accent: prefs.accent.color)
                }
                explanation(
                    String(
                        localized:
                            "A streak day is a selected day where you reach your goal (25 minutes without one). Other days never break your streak, and today can't break it until the day is over."
                    ))
            }
            .padding(15)
        }
        .onAppear { custom = Choice.of(focus.dailyGoalMinutes) == .custom }
        // A goal between whole hours, such as one taken from the suggestion, shows the stepper.
        .onChange(of: focus.dailyGoalMinutes) { _, minutes in
            if Choice.of(minutes) == .custom { custom = true }
        }
    }

    private func explanation(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Seven round keys, Monday first: the chosen days in the accent colour.
private struct WeekdayToggles: View {
    @Binding var days: Set<Int>
    let accent: Color

    var body: some View {
        let calendar = Calendar.current
        HStack(spacing: 6) {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.remove(day) } else { days.insert(day) }
                } label: {
                    Text(verbatim: calendar.veryShortStandaloneWeekdaySymbols[day - 1])
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? .white : Theme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(on ? accent : Theme.control))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(calendar.standaloneWeekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
