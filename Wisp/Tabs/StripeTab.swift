import SwiftUI

/// Stripe's tab (board 17): revenue for today or the week, and the latest payments.
struct StripeTab: View {
    @ObservedObject var store: StripeStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected, .rejected:
                KeyedStateCard(service: "Stripe", status: store.status, openSettings: openStripeSettings)
            case .connecting, .connected:
                if store.charges == nil {
                    Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else {
                    // Moves "today" on at midnight; only runs while the tab shows.
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        content(store.summary(store.range, now: context.date))
                    }
                }
            }
        }
        .onAppear {
            store.setVisible(true, by: "tab")
            store.acknowledge()
        }
        // What arrives while you look counts as seen.
        .onChange(of: store.news) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "tab") }
    }

    private func content(_ summary: StripeSummary) -> some View {
        HStack(spacing: 8) {
            // Only the oldest charges fall off: today is complete when the oldest one read is older.
            RevenueCard(
                summary: summary, range: store.range,
                isComplete: store.isComplete
                    || (store.range == .today
                        && (store.charges?.last?.created ?? .distantPast) < StripeRange.today.start(now: Date()))
            )
            .frame(width: 180)
            RecentPaymentsCard(charges: Array(summary.recent.prefix(3)), range: store.range)
        }
    }

    private func openStripeSettings() {
        SettingsNavigation.shared.page = store.hasKey ? .stripe : .integrations
        if !store.hasKey { SettingsNavigation.shared.openSetup(of: .stripe) }
        openSettings()
    }
}

/// On the right of the tab bar: *Test mode* and Today / 7 days (board 17).
struct StripeToolbar: View {
    @ObservedObject var store: StripeStore

    var body: some View {
        if store.status == .connected || store.status == .connecting {
            HStack(spacing: 8) {
                if store.isTestMode {
                    ServiceWordPill(text: String(localized: "Test mode"), color: Theme.warning, height: 22)
                }
                SegmentedControl(
                    selection: $store.range, values: StripeRange.allCases,
                    title: { $0 == .today ? String(localized: "Today") : String(localized: "7 days") },
                    height: 26, fontSize: 12.5)
            }
        }
    }
}

private struct RevenueCard: View {
    let summary: StripeSummary
    let range: StripeRange
    let isComplete: Bool

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text(range == .today ? String(localized: "Revenue today") : String(localized: "Revenue · 7 days"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 4)
                // More charges than wisp reads: at least this much.
                Text(verbatim: (isComplete ? "" : "≥ ") + StripeMoney.format(summary.revenue, currency: summary.currency ?? "usd"))
                    .font(.system(size: 29, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                HStack(spacing: 10) {
                    Text(String(localized: "\(summary.succeeded) succeeded")).foregroundStyle(Theme.ok)
                    if summary.failed > 0 {
                        Text(String(localized: "\(summary.failed) failed")).foregroundStyle(Theme.redText)
                    }
                }
                .font(.system(size: 13))
                .lineLimit(1)
            }
            .padding(.horizontal, 15)
            .padding(.top, 17)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct RecentPaymentsCard: View {
    let charges: [StripeCharge]
    let range: StripeRange

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recent payments")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.bottom, 4)
                if charges.isEmpty {
                    Spacer(minLength: 0)
                    Text(range == .today ? String(localized: "No payments today") : String(localized: "No payments this week"))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    ForEach(Array(charges.enumerated()), id: \.element.id) { index, charge in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1) }
                        PaymentRow(charge: charge, range: range)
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

private struct PaymentRow: View {
    let charge: StripeCharge
    let range: StripeRange

    var body: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .frame(width: 16, alignment: .leading)
            Text(verbatim: StripeMoney.format(charge.amount, currency: charge.currency))
                .font(.system(size: 14.5, weight: .bold))
                .monospacedDigit()
                .fixedSize()
                .frame(minWidth: 74, alignment: .leading)
                .padding(.trailing, 8)
            Text(verbatim: StripeWords.detail(charge))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: range == .today ? charge.created.clockTime : charge.created.formatted(.dateTime.weekday(.abbreviated)))
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(height: 34)
    }

    private var color: Color {
        switch charge.status {
        case .succeeded: Theme.ok
        case .failed: Theme.badge
        case .pending: Theme.warning
        }
    }
}

enum StripeWords {
    /// "Succeeded · Visa 4242", "Failed · card declined".
    static func detail(_ charge: StripeCharge) -> String {
        switch charge.status {
        case .succeeded:
            let card = [charge.brand.map(brand), charge.last4].compactMap { $0 }.joined(separator: " ")
            return card.isEmpty ? String(localized: "Succeeded") : String(localized: "Succeeded · \(card)")
        case .failed:
            return String(localized: "Failed · \(reason(charge.failureCode))")
        case .pending:
            return String(localized: "Pending")
        }
    }

    static func brand(_ brand: String) -> String {
        switch brand {
        case "amex": "Amex"
        case "mastercard": "Mastercard"
        case "visa": "Visa"
        default: brand.capitalized
        }
    }

    static func reason(_ code: String?) -> String {
        switch code {
        case "card_declined": String(localized: "card declined")
        case "insufficient_funds": String(localized: "insufficient funds")
        case "expired_card": String(localized: "expired card")
        case "incorrect_cvc": String(localized: "incorrect CVC")
        case "processing_error": String(localized: "processing error")
        case nil: String(localized: "no reason given")
        case let code?: code.replacingOccurrences(of: "_", with: " ")
        }
    }
}

/// Stripe on Home (board 16): today's revenue and how many failed.
struct StripeHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = StripeStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            tile(store.summary(.today, now: context.date))
        }
        .onAppear {
            store.setVisible(true, by: "home")
            store.acknowledge()
        }
        .onChange(of: store.news) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "home") }
    }

    private func tile(_ summary: StripeSummary) -> some View {
        let label = String(localized: "Stripe · today")
        if !store.hasKey {
            return HomeServiceTile(label: label, value: "–", detail: String(localized: "Not connected"), place: place)
        }
        // The tab has the details; the tile only says something is wrong.
        if case .rejected = store.status {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Key refused"), detailColor: Theme.redText, place: place)
        }
        let detail: String
        let color: Color
        if summary.failed > 0 {
            detail = String(localized: "\(summary.failed) failed")
            color = Theme.redText
        } else {
            detail = String(localized: "\(summary.succeeded) succeeded")
            color = Theme.textSecondary
        }
        return HomeServiceTile(
            label: label, value: store.charges == nil ? "–" : StripeMoney.format(summary.revenue, currency: summary.currency ?? "usd"),
            detail: detail, detailColor: color, place: place,
            lines: summary.recent.map { "\(StripeMoney.format($0.amount, currency: $0.currency)) · \(StripeWords.detail($0))" })
    }
}
