import SwiftUI

/// Resend's tab (board 18): how many emails went out in the last 24 hours, and the latest with
/// whether they arrived or bounced.
struct ResendTab: View {
    @ObservedObject var store: ResendStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected, .rejected:
                KeyedStateCard(service: "Resend", status: store.status, openSettings: openResendSettings)
            case .connecting, .connected:
                if store.emails == nil {
                    Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        content(store.summary(now: context.date))
                    }
                }
            }
        }
        .onAppear {
            store.setVisible(true, by: "tab")
            store.acknowledge()
        }
        .onChange(of: store.newBounces) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "tab") }
    }

    private func content(_ summary: ResendSummary) -> some View {
        HStack(spacing: 8) {
            Card {
                VStack(spacing: 0) {
                    count(String(localized: "Sent"), summary.sent, Theme.textPrimary)
                    Spacer(minLength: 0)
                    count(String(localized: "Delivered"), summary.delivered, Theme.ok)
                    Spacer(minLength: 0)
                    count(String(localized: "Bounced"), summary.bounced, Theme.warning)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 16)
            }
            .frame(width: 140)
            RecentEmailsCard(emails: Array(summary.shown(store.filter).prefix(2)), filter: store.filter)
        }
    }

    private func count(_ label: String, _ value: Int, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            Text(verbatim: "\(value)").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(color)
        }
    }

    private func openResendSettings() {
        SettingsNavigation.shared.page = store.hasKey ? .resend : .integrations
        if !store.hasKey { SettingsNavigation.shared.openSetup(of: .resend) }
        openSettings()
    }
}

/// On the right of the tab bar: *Last 24 hours* and All / Bounced (board 18).
struct ResendToolbar: View {
    @ObservedObject var store: ResendStore

    var body: some View {
        if store.status == .connected || store.status == .connecting {
            HStack(spacing: 10) {
                Text("Last 24 hours").font(.system(size: 13)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                SegmentedControl(
                    selection: $store.filter, values: ResendFilter.allCases,
                    title: { $0 == .all ? String(localized: "All") : String(localized: "Bounced") },
                    height: 26, fontSize: 12.5)
            }
        }
    }
}

private struct RecentEmailsCard: View {
    let emails: [ResendEmail]
    let filter: ResendFilter

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recent emails")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.bottom, 6)
                if emails.isEmpty {
                    Spacer(minLength: 0)
                    Text(filter == .all ? String(localized: "No emails in the last 24 hours") : String(localized: "Nothing bounced"))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    ForEach(Array(emails.enumerated()), id: \.element.id) { index, email in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1) }
                        EmailRow(email: email)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct EmailRow: View {
    let email: ResendEmail

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: email.subject.isEmpty ? String(localized: "(no subject)") : email.subject)
                    .font(.system(size: 14.5, weight: .bold))
                    .lineLimit(1)
                Text(String(localized: "to \(email.to.first ?? "") · \(email.created.clockTime)"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            ServiceWordPill(text: ResendWords.outcome(email.outcome), color: ResendWords.color(email.outcome), height: 22)
        }
        .frame(height: 52)
    }
}

enum ResendWords {
    static func outcome(_ outcome: ResendEmail.Outcome) -> String {
        switch outcome {
        case .delivered: String(localized: "Delivered")
        case .bounced: String(localized: "Bounced")
        case .complained: String(localized: "Spam")
        case .failed: String(localized: "Failed")
        case .sending: String(localized: "Sending")
        }
    }

    static func color(_ outcome: ResendEmail.Outcome) -> Color {
        switch outcome {
        case .delivered: Theme.ok
        case .bounced, .complained: Theme.warning
        case .failed: Theme.redText
        case .sending: Theme.textSecondary
        }
    }
}

/// Resend on Home (board 16): emails of the last 24 hours and how many bounced.
struct ResendHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = ResendStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            tile(store.summary(now: context.date))
        }
        .onAppear {
            store.setVisible(true, by: "home")
            store.acknowledge()
        }
        .onChange(of: store.newBounces) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "home") }
    }

    private func tile(_ summary: ResendSummary) -> HomeServiceTile {
        let label = String(localized: "Resend · 24 h")
        guard store.hasKey else {
            return HomeServiceTile(label: label, value: "–", detail: String(localized: "Not connected"), place: place)
        }
        // The tab has the details; the tile only says something is wrong.
        if case .rejected = store.status {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Key refused"), detailColor: Theme.redText, place: place)
        }
        let bounced = summary.bounced > 0
        return HomeServiceTile(
            label: label, value: store.emails == nil ? "–" : "\(summary.sent)",
            detail: bounced ? String(localized: "\(summary.bounced) bounced") : String(localized: "\(summary.delivered) delivered"),
            detailColor: bounced ? Theme.warning : Theme.textSecondary, place: place,
            lines: summary.recent.prefix(3).map {
                "\($0.subject.isEmpty ? String(localized: "(no subject)") : $0.subject) · \(ResendWords.outcome($0.outcome))"
            })
    }
}
