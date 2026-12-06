import SwiftUI

/// Settings → Stripe (board 23): the restricted key with *Test*, the Home tile and the
/// closed-notch statuses.
struct StripePage: View {
    @ObservedObject var store: StripeStore
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        KeyedSettingsPage(
            title: "Stripe",
            subtitle: String(localized: "Read-only. wisp never creates, changes or refunds anything."),
            status: status,
            keyLabel: String(localized: "Restricted key"),
            keyPrompt: "rk_live_… / rk_test_…",
            help: String(
                localized:
                    "Create in Stripe → API keys → custom permissions, with Read on Balance, Charges and PaymentIntents. Stored in the Keychain on this Mac only."
            ),
            hasStoredKey: store.hasKey,
            test: { await store.test($0) },
            disconnect: { store.disconnect() },
            toggles: {
                KeyedCheckRow(String(localized: "Show tile on Home"), isOn: homeTile)
                KeyedCheckRow(String(localized: "Failed payments in closed notch"), isOn: $store.notifyFailed)
                KeyedCheckRow(String(localized: "New payments in closed notch"), isOn: $store.notifyPayments)
            }
        )
        .onAppear { store.acknowledge() }
    }

    private var status: (text: String, color: Color)? {
        switch store.status {
        case .notConnected: nil
        case .connecting: (String(localized: "Checking…"), Theme.textSecondary)
        case .connected:
            store.isTestMode
                ? (String(localized: "Connected · test mode"), Theme.ok) : (String(localized: "Connected"), Theme.ok)
        case .rejected: (String(localized: "Key refused"), Theme.redText)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.stripe) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.stripe, shown: $0) })
    }
}
