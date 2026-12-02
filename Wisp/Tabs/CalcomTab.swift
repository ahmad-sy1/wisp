import SwiftUI

/// Cal.com's tab (board 19): the next booking with *Join*, and the ones after it.
struct CalcomTab: View {
    @ObservedObject var store: CalcomStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected, .rejected:
                KeyedStateCard(service: "Cal.com", status: store.status, openSettings: openCalcomSettings)
            case .connecting, .connected:
                if store.bookings == nil {
                    Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        content(store.upcoming(now: context.date), now: context.date)
                    }
                }
            }
        }
        .onAppear { store.setVisible(true, by: "tab") }
        .onDisappear { store.setVisible(false, by: "tab") }
    }

    @ViewBuilder
    private func content(_ bookings: [CalcomBooking], now: Date) -> some View {
        if let next = bookings.first {
            HStack(spacing: 8) {
                NextBookingCard(booking: next, now: now) { store.join(next) }
                    .frame(width: 230)
                UpcomingCard(bookings: Array(bookings.dropFirst().prefix(2)))
            }
        } else {
            CenteredStateCard(
                symbol: WispTab.calcom.symbol, title: String(localized: "No bookings coming up"),
                message: String(localized: "New bookings show up here.")
            ) {
                Button("Refresh") { store.refresh() }.buttonStyle(FillButtonStyle(height: 28))
            }
        }
    }

    private func openCalcomSettings() {
        SettingsNavigation.shared.page = store.hasKey ? .calcom : .integrations
        if !store.hasKey { SettingsNavigation.shared.openSetup(of: .calcom) }
        openSettings()
    }
}

/// On the right of the tab bar: *Open Cal.com* (board 19).
struct CalcomToolbar: View {
    @ObservedObject var store: CalcomStore

    var body: some View {
        if store.hasKey {
            Button("Open Cal.com") { NSWorkspace.shared.open(CalcomLinks.bookings) }
                .buttonStyle(SecondaryButtonStyle(height: 26))
                .font(.system(size: 12.5))
        }
    }
}

private struct NextBookingCard: View {
    let booking: CalcomBooking
    let now: Date
    let join: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(dayLabel).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 6)
                    Text(CalcomSchedule.relative(to: booking.start, now: now))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.info)
                        .lineLimit(1)
                }
                Text(verbatim: "\(booking.start.clockTime) – \(booking.end.clockTime)")
                    .font(.system(size: 21, weight: .bold))
                    .monospacedDigit()
                    .padding(.top, 10)
                Text(verbatim: booking.title)
                    .font(.system(size: 14.5))
                    .lineLimit(1)
                    .padding(.top, 4)
                Text(verbatim: detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 3)
                Spacer(minLength: 6)
                if booking.videoURL != nil {
                    Button("Join", action: join)
                        .buttonStyle(AccentButtonStyle(height: 26))
                        .focusable(false)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 15)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var dayLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(booking.start) { return String(localized: "Next · today") }
        if calendar.isDateInTomorrow(booking.start) { return String(localized: "Next · tomorrow") }
        return String(localized: "Next · \(booking.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))")
    }

    private var detail: String {
        [booking.with.map { String(localized: "with \($0)") }, booking.place].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct UpcomingCard: View {
    let bookings: [CalcomBooking]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Upcoming")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.bottom, 6)
                if bookings.isEmpty {
                    Spacer(minLength: 0)
                    Text("Nothing else planned")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    ForEach(Array(bookings.enumerated()), id: \.element.id) { index, booking in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1) }
                        row(booking)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func row(_ booking: CalcomBooking) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(verbatim: booking.start.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                Text(verbatim: booking.start.formatted(.dateTime.day()))
                    .font(.system(size: 18, weight: .semibold))
                    .monospacedDigit()
            }
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: booking.title).font(.system(size: 14.5, weight: .bold)).lineLimit(1)
                Text(
                    verbatim: ["\(booking.start.clockTime) – \(booking.end.clockTime)", booking.with].compactMap { $0 }
                        .joined(separator: " · ")
                )
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 52)
    }
}

/// Cal.com on Home (board 16): when the next booking starts and how long it takes.
struct CalcomHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = CalcomStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            tile(store.upcoming(now: context.date))
        }
        .onAppear { store.setVisible(true, by: "home") }
        .onDisappear { store.setVisible(false, by: "home") }
    }

    private func tile(_ bookings: [CalcomBooking]) -> HomeServiceTile {
        let label = String(localized: "Cal.com · next")
        guard store.hasKey else {
            return HomeServiceTile(label: label, value: "–", detail: String(localized: "Not connected"), place: place)
        }
        // The tab has the details; the tile only says something is wrong.
        if case .rejected = store.status {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Key refused"), detailColor: Theme.redText, place: place)
        }
        guard let next = bookings.first else {
            return HomeServiceTile(
                label: label, value: "–", detail: store.bookings == nil ? "" : String(localized: "Nothing planned"), place: place)
        }
        let isToday = Calendar.current.isDateInToday(next.start)
        return HomeServiceTile(
            label: label,
            value: isToday ? next.start.clockTime : next.start.formatted(.dateTime.weekday(.abbreviated).day()),
            detail: String(localized: "\(next.minutes) min"), place: place,
            lines: bookings.prefix(3).map { "\($0.start.clockTime) · \($0.title)" })
    }
}
