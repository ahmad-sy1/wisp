import SwiftUI

/// n8n's tab (board 21): failed runs today and each workflow's last run with why it failed.
struct N8nTab: View {
    @ObservedObject var store: N8nStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected, .rejected:
                KeyedStateCard(service: "n8n", status: store.status, openSettings: openN8nSettings)
            case .connecting, .connected:
                if store.isReachable == false && store.workflows == nil {
                    CenteredStateCard(
                        symbol: WispTab.n8n.symbol, title: String(localized: "n8n isn't running"),
                        message: String(localized: "Nothing answers at \(N8nServer.label(store.server)).")
                    ) {
                        Button("Try again") { store.refresh() }.buttonStyle(FillButtonStyle(height: 28))
                    }
                } else if store.workflows == nil {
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
        .onChange(of: store.newFailures) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "tab") }
    }

    private func content(_ summary: N8nSummary) -> some View {
        HStack(spacing: 8) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Failed runs today").font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 4)
                    Text(verbatim: count(summary.failed))
                        .font(.system(size: 40, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(summary.failed > 0 ? Theme.redText : Theme.textPrimary)
                    Spacer(minLength: 4)
                    Text(footer(summary))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 15)
                .padding(.top, 17)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(width: 170)
            WorkflowsCard(rows: Array(summary.rows.prefix(2)), failures: store.failures)
        }
    }

    private func footer(_ summary: N8nSummary) -> String {
        guard let last = summary.lastRun else { return String(localized: "No runs today") }
        return summary.runs == 1
            ? String(localized: "of 1 run · last \(last.clockTime)")
            : String(localized: "of \(count(summary.runs)) runs · last \(last.clockTime)")
    }

    private func count(_ number: Int) -> String { store.isCut ? "\(number)+" : "\(number)" }

    private func openN8nSettings() {
        SettingsNavigation.shared.page = store.hasKey ? .n8n : .integrations
        if !store.hasKey { SettingsNavigation.shared.openSetup(of: .n8n) }
        openSettings()
    }
}

/// On the right of the tab bar: the server and whether it runs (board 21).
struct N8nToolbar: View {
    @ObservedObject var store: N8nStore

    var body: some View {
        if store.hasKey {
            HStack(spacing: 10) {
                Text(verbatim: N8nServer.label(store.server))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let reachable = store.isReachable {
                    HStack(spacing: 6) {
                        Circle().fill(reachable ? Theme.ok : Theme.badge).frame(width: 7, height: 7)
                        Text(reachable ? String(localized: "Running") : String(localized: "Not reachable"))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .fixedSize()
                }
            }
        }
    }
}

private struct WorkflowsCard: View {
    let rows: [N8nRow]
    let failures: [String: N8nFailure]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Workflows")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.bottom, 6)
                if rows.isEmpty {
                    Spacer(minLength: 0)
                    Text("No runs yet")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1) }
                        WorkflowRow(row: row, failure: failures[row.last.id])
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

private struct WorkflowRow: View {
    let row: N8nRow
    let failure: N8nFailure?

    var body: some View {
        HStack(spacing: 0) {
            Circle().fill(color).frame(width: 6, height: 6).frame(width: 16, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.workflow.name).font(.system(size: 14.5, weight: .bold)).lineLimit(1)
                Text(verbatim: N8nWords.detail(row.last, failure: failure))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(
                verbatim: Calendar.current.isDateInToday(row.last.started)
                    ? row.last.started.clockTime : row.last.started.formatted(.dateTime.day().month(.abbreviated))
            )
            .font(.system(size: 13))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(height: 52)
    }

    private var color: Color {
        switch row.last.status {
        case .success: Theme.ok
        case .failed: Theme.badge
        case .running, .waiting: Theme.warning
        case .canceled: Theme.textFaint
        }
    }
}

/// n8n on Home (board 16): how many runs failed today.
struct N8nHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = N8nStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            tile(store.summary(now: context.date))
        }
        .onAppear {
            store.setVisible(true, by: "home")
            store.acknowledge()
        }
        .onChange(of: store.newFailures) { _, _ in store.acknowledge() }
        .onDisappear { store.setVisible(false, by: "home") }
    }

    private func tile(_ summary: N8nSummary) -> HomeServiceTile {
        let label = String(localized: "n8n · today")
        guard store.hasKey else {
            return HomeServiceTile(label: label, value: "–", detail: String(localized: "Not connected"), place: place)
        }
        // The tab has the details; the tile only says something is wrong.
        if case .rejected = store.status {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Key refused"), detailColor: Theme.redText, place: place)
        }
        if store.isReachable == false {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Not reachable"), detailColor: Theme.redText, place: place)
        }
        return HomeServiceTile(
            label: label, value: store.workflows == nil ? "–" : store.isCut ? "\(summary.failed)+" : "\(summary.failed)",
            valueColor: summary.failed > 0 ? Theme.redText : Theme.textPrimary,
            detail: summary.failed == 1 ? String(localized: "failed run") : String(localized: "failed runs"), place: place,
            lines: summary.rows.prefix(3).map { "\($0.workflow.name) · \(N8nWords.detail($0.last, failure: nil))" })
    }
}
