import SwiftUI

/// Settings → WHOOP (board 10.9): what reaches the notch, the morning, and how strain reads.
struct WhoopPage: View {
    @ObservedObject var store: WhoopStore
    @ObservedObject private var prefs = Preferences.shared
    @State private var disconnecting = false

    var body: some View {
        // "synced 5 min ago" moves along while the page is open.
        TimelineView(.periodic(from: .now, by: 60)) { context in page(now: context.date) }
            .confirmationDialog("Disconnect WHOOP?", isPresented: $disconnecting) {
                Button("Disconnect", role: .destructive) {
                    // Stays in Integrations as not connected; ✕ takes it out.
                    prefs.addedIntegrations.insert(.whoop)
                    store.disconnect()
                }
            } message: {
                Text("wisp disconnects and deletes its key from your Keychain.")
            }
    }

    private func page(now: Date) -> some View {
        SettingsPage(
            title: "WHOOP", icon: ServiceIcon(letters: "W", color: Color(hex: IntegrationCatalog.info(.whoop)!.tint), size: .header),
            status: status(now: now),
            action: {
                Button(store.hasConnection ? "Manage" : "Connect") { SettingsNavigation.shared.openSetup(of: .whoop) }
                    .buttonStyle(.settings)
            }
        ) {
            SettingsGroup(header: String(localized: "In your notch")) {
                SettingsToggle(
                    String(localized: "Recovery on Home"), subtitle: String(localized: "A tile with today's recovery"), isOn: homeTile)
                SettingsToggle(
                    String(localized: "Recovery in the closed notch"),
                    subtitle: String(localized: "Only in the morning, until you open wisp"), isOn: $store.showsInClosedNotch)
            }
            SettingsGroup(header: String(localized: "Notifications")) {
                SettingsToggle(
                    String(localized: "Recovery is ready"),
                    subtitle: String(localized: "A short flash, once in the morning when your score is in"), isOn: $store.notifyReady)
            }
            SettingsGroup(header: String(localized: "Options")) {
                SettingsRow(
                    String(localized: "Morning starts at"), subtitle: String(localized: "Recovery shows up from this time, until noon")
                ) {
                    Picker("Morning starts at", selection: $store.morning.start) {
                        ForEach(WhoopMorning.starts, id: \.self) { minutes in
                            Text(verbatim: String(format: "%02d:%02d", minutes / 60, minutes % 60)).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsRow(String(localized: "Show strain as"), subtitle: String(localized: "Score is 0 to 21, percent is easier to read"))
                {
                    SegmentedControl(
                        selection: $store.strainAsPercent, values: [false, true],
                        label: { .text($0 ? "%" : String(localized: "Score")) }, height: 28, fontSize: 12.5)
                }
            }
            HStack(alignment: .top, spacing: 16) {
                Text("wisp checks WHOOP every 30 minutes. Your data stays on this Mac.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if store.hasConnection {
                    Button("Disconnect WHOOP") { disconnecting = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.redText)
                }
            }
        }
    }

    /// "Connected · signed in as Ahmad · synced 5 min ago".
    private func status(now: Date) -> SettingsStatus {
        switch store.status {
        case .notConnected: return SettingsStatus(text: String(localized: "Not connected"), color: Theme.textSecondary)
        case .signedOut: return SettingsStatus(text: String(localized: "Signed out · reconnect"), color: Theme.badge)
        case .connecting: return SettingsStatus(text: String(localized: "Connecting…"), color: Theme.info)
        case .connected:
            let parts = [
                String(localized: "Connected"), store.firstName.map { String(localized: "signed in as \($0)") },
                store.lastSync.map { sync in
                    let minutes = Int(now.timeIntervalSince(sync) / 60)
                    return minutes < 1 ? String(localized: "synced just now") : String(localized: "synced \(minutes) min ago")
                },
            ]
            return SettingsStatus(text: parts.compactMap { $0 }.joined(separator: " · "), color: Theme.ok)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.whoop) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.whoop, shown: $0) })
    }
}
