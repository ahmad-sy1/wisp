import SwiftUI

/// WHOOP on Home (board 11.2). Small: the recovery ring and one line. Medium: a big ring and
/// four values. Large: recovery, sleep and strain.
struct WhoopHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = WhoopStore.shared

    var body: some View {
        Card {
            Group {
                if let today = store.today, !today.isEmpty, case .connected = store.status {
                    switch place {
                    case .small: small(today)
                    case .medium: medium(today)
                    case .large: large(today)
                    }
                } else {
                    empty
                }
            }
            .padding(.horizontal, place == .small ? 12 : 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .onAppear {
            store.viewShown(true)
            store.syncIfStale()
        }
        .onDisappear { store.viewShown(false) }
    }

    private var icon: some View {
        ServiceIcon(letters: "W", color: Color(hex: IntegrationCatalog.info(.whoop)!.tint), size: place == .small ? .tab : .row)
    }

    private var empty: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "WHOOP").font(.system(size: 13.5, weight: .semibold))
                Text(emptyText).font(.system(size: 12)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
    }

    private var emptyText: String {
        switch store.status {
        case .notConnected: String(localized: "Not connected")
        case .signedOut: String(localized: "Signed out · reconnect")
        case .connecting: String(localized: "Connecting…")
        case .connected: String(localized: "No data yet")
        }
    }

    // MARK: Values

    private func sleep(_ today: WhoopToday) -> String { today.sleep.map { WhoopFormat.duration($0.asleep) } ?? "–" }
    private func strain(_ today: WhoopToday) -> String {
        today.strain.map { WhoopFormat.strain($0.score, asPercent: store.strainAsPercent) } ?? "–"
    }

    private func ring(_ recovery: WhoopToday.Recovery?, side: CGFloat, line: CGFloat, font: CGFloat, percent: Bool) -> some View {
        FocusRing(
            progress: Double(recovery?.score ?? 0) / 100, color: recovery.map { WhoopColors.zone($0.score) } ?? Theme.control,
            lineWidth: line
        ) {
            Text(verbatim: recovery.map { percent ? "\($0.score)%" : "\($0.score)" } ?? "–")
                .font(.system(size: font, weight: .bold))
                .monospacedDigit()
        }
        .frame(width: side, height: side)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 10.5, weight: .medium)).tracking(0.6).foregroundStyle(Theme.textSecondary)
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.textSecondary).lineLimit(1)
    }

    // MARK: Sizes

    /// The icon goes when the values need its room: Dutch words with a strain above 10.
    private func small(_ today: WhoopToday) -> some View {
        ViewThatFits(in: .horizontal) {
            smallRow(today, showsIcon: true)
            smallRow(today, showsIcon: false)
        }
    }

    private func smallRow(_ today: WhoopToday, showsIcon: Bool) -> some View {
        HStack(spacing: 11) {
            ring(today.recovery, side: 46, line: 5, font: 13, percent: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(today.recovery.map { String(localized: "Recovery \($0.score)%") } ?? String(localized: "Not scored yet"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                detail(String(localized: "Sleep \(sleep(today)) · Strain \(strain(today))"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsIcon { icon }
        }
    }

    private func medium(_ today: WhoopToday) -> some View {
        HStack(spacing: 18) {
            VStack(spacing: 6) {
                ring(today.recovery, side: 92, line: 8, font: 18, percent: true)
                detail(String(localized: "Recovery"))
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
                value(String(localized: "Sleep"), sleep(today))
                value(String(localized: "Strain"), strain(today))
                value(String(localized: "HRV"), today.recovery.map { "\($0.hrv) ms" } ?? "–")
                value(String(localized: "Resting HR"), today.recovery.map { "\($0.restingHeartRate)" } ?? "–")
            }
        }
    }

    private func value(_ name: String, _ text: String) -> some View {
        GridRow {
            detail(name)
            Text(verbatim: text)
                .font(.system(size: 13.5, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .gridColumnAlignment(.trailing)
        }
    }

    private func large(_ today: WhoopToday) -> some View {
        HStack(spacing: 22) {
            ring(today.recovery, side: 98, line: 8, font: 18, percent: true)
            VStack(alignment: .leading, spacing: 4) {
                label(String(localized: "RECOVERY"))
                Text(advice(today.recovery)).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                if let recovery = today.recovery {
                    detail(String(localized: "HRV \(recovery.hrv) ms · RHR \(recovery.restingHeartRate)"))
                }
            }
            column(
                String(localized: "SLEEP"), sleep(today), detail: today.sleep?.performance.map { String(localized: "\($0)% performance") }
            ) {
                if let sleep = today.sleep { SegmentBar(parts: WhoopColors.stages(sleep)) }
            }
            column(String(localized: "STRAIN"), strain(today), detail: store.strainAsPercent ? nil : String(localized: "Scale 0–21")) {
                if let strain = today.strain {
                    SegmentBar(parts: [.init(value: strain.score, color: WhoopColors.strain)], total: WhoopToday.Strain.maximum)
                }
            }
        }
    }

    private func column(_ name: String, _ text: String, detail: String?, @ViewBuilder bar: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            label(name)
            Text(verbatim: text).font(.system(size: 20, weight: .bold)).monospacedDigit().lineLimit(1)
            bar().frame(height: 6)
            self.detail(detail ?? " ")
        }
        .frame(maxWidth: 110, alignment: .leading)
    }

    private func advice(_ recovery: WhoopToday.Recovery?) -> String {
        guard let recovery else { return String(localized: "Not scored yet") }
        return switch RecoveryZone(recovery.score) {
        case .green: String(localized: "Good to push")
        case .yellow: String(localized: "Take it steady")
        case .red: String(localized: "Take it easy")
        }
    }
}
