import SwiftUI

/// Focus on Home (board 11.4): today's time against the goal, or the session under way. Small:
/// one line. Medium and large: with this week's bars.
struct FocusHomeItem: View {
    let place: HomePlace
    @ObservedObject private var focus = FocusStore.shared
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        // Built once per change, not every second: the history only changes when a session ends.
        let summary = FocusHomeSummary(history: focus.history, rule: focus.streakRule, now: .now)
        Card {
            Group {
                if place == .small {
                    if focus.isActive { ticking { smallSession(now: $0) } } else { smallToday(summary) }
                } else {
                    wide(summary)
                }
            }
            .padding(.horizontal, place == .small ? 12 : 14)
            .padding(.vertical, place == .small ? 9 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func wide(_ summary: FocusHomeSummary) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                title
                Spacer(minLength: 4)
                if focus.isActive { ticking { session(now: $0) } } else { today(summary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FocusWeekMini(summary: summary, accent: prefs.accent.color)
                .frame(width: place == .large ? 240 : 112)
        }
    }

    /// Only the ring and the time of a running session need a ticking clock, and only while
    /// Home is open.
    @ViewBuilder private func ticking<Content: View>(@ViewBuilder _ content: @escaping (Date) -> Content) -> some View {
        if focus.phase.isRunning {
            TimelineView(.periodic(from: .now, by: 1)) { context in content(context.date) }
        } else {
            content(.now)
        }
    }

    private var title: some View {
        Text("Focus").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
    }

    // MARK: Medium and large

    private func session(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            FocusRing(progress: focus.progress(at: now), color: prefs.accent.color, lineWidth: 4) { EmptyView() }
                .frame(width: 34, height: 34)
                .padding(.bottom, 6)
            Text(verbatim: FocusClock.text(focus.remaining(at: now)))
                .font(.system(size: 24, weight: .bold))
                .monospacedDigit()
            detail(focus.task?.name ?? String(localized: "Focus"))
        }
    }

    @ViewBuilder private func today(_ summary: FocusHomeSummary) -> some View {
        Text(verbatim: FocusTime.text(summary.today))
            .font(.system(size: 24, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
        if let goal = summary.goal {
            // The streak gets its own line when it doesn't fit next to the goal.
            ViewThatFits(in: .horizontal) {
                detail(goalText(summary))
                VStack(alignment: .leading, spacing: 2) {
                    detail(String(localized: "of \(FocusTime.goal(goal))"))
                    detail(String(localized: "\(summary.streak) days"))
                }
            }
            detail(String(localized: "Week \(FocusTime.text(summary.weekTotal))"))
        } else {
            detail(String(localized: "This week \(FocusTime.text(summary.weekTotal))"))
        }
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
    }

    /// "of 2h · 11 days"; the streak only when there is one.
    private func goalText(_ summary: FocusHomeSummary) -> String {
        guard let goal = summary.goal else { return "" }
        let of = String(localized: "of \(FocusTime.goal(goal))")
        return summary.streak > 0 ? of + " · " + String(localized: "\(summary.streak) days") : of
    }

    // MARK: Small

    private func smallSession(now: Date) -> some View {
        HStack(spacing: 11) {
            FocusRing(progress: focus.progress(at: now), color: prefs.accent.color, lineWidth: 4) { EmptyView() }
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                title
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    smallTime(FocusClock.text(focus.remaining(at: now)))
                    detail(focus.task?.name ?? String(localized: "Focus"))
                }
            }
        }
    }

    private func smallToday(_ summary: FocusHomeSummary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                title
                Spacer(minLength: 6)
                if summary.goal != nil { detail(goalText(summary)) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                smallTime(FocusTime.text(summary.today))
                if summary.goal == nil {
                    detail(String(localized: "This week \(FocusTime.text(summary.weekTotal))"))
                }
            }
            if let share = summary.goalShare {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.activeTab)
                        Capsule().fill(prefs.accent.color).frame(width: geometry.size.width * share)
                    }
                }
                .frame(height: 3)
                .padding(.top, 2)
            }
        }
    }

    private func smallTime(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 15, weight: .semibold))
            .monospacedDigit()
    }
}

/// Seven small bars, Monday to Sunday: today in the accent colour, coming days a dot, and a
/// dashed line at the goal.
private struct FocusWeekMini: View {
    let summary: FocusHomeSummary
    let accent: Color

    private let labelHeight: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let area = max(0, geometry.size.height - labelHeight)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(summary.bars, id: \.day) { bar in column(bar, area: area) }
                }
                if let goal = summary.goal, summary.scale > 0 {
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
                    }
                    .stroke(Theme.textFaint, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .frame(height: 1)
                    .offset(y: area * (1 - goal / summary.scale))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func column(_ bar: FocusHomeSummary.Bar, area: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Color.clear
                if bar.isFuture {
                    Circle().fill(Theme.trackOff).frame(width: 3, height: 3)
                } else {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(bar.isToday ? accent : Theme.trackOff)
                        .frame(width: 11, height: FocusBars.height(bar.seconds, scale: summary.scale, area: area))
                }
            }
            .frame(height: area)
            Text(verbatim: bar.letter)
                .font(.system(size: 10, weight: bar.isToday ? .semibold : .regular))
                .foregroundStyle(bar.isToday ? Theme.textPrimary : Theme.textSecondary)
                .frame(height: labelHeight, alignment: .bottom)
        }
        .frame(maxWidth: .infinity)
    }
}
