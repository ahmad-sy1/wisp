import SwiftUI

/// Settings → Cal.com (board 23's build): the API key with *Test*, the Home tile and the countdown.
struct CalcomPage: View {
    @ObservedObject var store: CalcomStore
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        KeyedSettingsPage(
            title: "Cal.com",
            subtitle: String(localized: "Read-only. wisp never books, moves or cancels anything."),
            status: status,
            keyLabel: String(localized: "API key"),
            keyPrompt: "cal_live_…",
            help: String(
                localized:
                    "Create in Cal.com → Settings → Developer → API keys. Stored in the Keychain on this Mac only."),
            hasStoredKey: store.hasKey,
            test: { await store.test($0) },
            disconnect: { store.disconnect() },
            toggles: {
                KeyedCheckRow(String(localized: "Show tile on Home"), isOn: homeTile)
                KeyedCheckRow(String(localized: "Bookings within 10 min in closed notch"), isOn: $store.notifySoon)
            }
        )
    }

    private var status: (text: String, color: Color)? {
        switch store.status {
        case .notConnected: nil
        case .connecting: (String(localized: "Checking…"), Theme.textSecondary)
        case .connected:
            (store.name.map { String(localized: "Connected · \($0)") } ?? String(localized: "Connected"), Theme.ok)
        case .rejected: (String(localized: "Key refused"), Theme.redText)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.calcom) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.calcom, shown: $0) })
    }
}
