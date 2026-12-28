import SwiftUI

/// Settings → Resend (board 23's build): the API key with *Test*, the Home tile and the bounce status.
struct ResendPage: View {
    @ObservedObject var store: ResendStore
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        KeyedSettingsPage(
            title: "Resend",
            subtitle: String(localized: "Read-only. wisp never sends, changes or deletes anything."),
            status: status,
            keyLabel: String(localized: "API key"),
            keyPrompt: "re_…",
            help: String(
                localized:
                    "Create in Resend → API Keys with Full access: a key with sending access only can't read emails. Stored in the Keychain on this Mac only."
            ),
            hasStoredKey: store.hasKey,
            test: { await store.test($0) },
            disconnect: { store.disconnect() },
            toggles: {
                KeyedCheckRow(String(localized: "Show tile on Home"), isOn: homeTile)
                KeyedCheckRow(String(localized: "Bounces in closed notch"), isOn: $store.notifyBounces)
            }
        )
        .onAppear { store.acknowledge() }
    }

    private var status: (text: String, color: Color)? {
        switch store.status {
        case .notConnected: nil
        case .connecting: (String(localized: "Checking…"), Theme.textSecondary)
        case .connected: (String(localized: "Connected"), Theme.ok)
        case .rejected: (String(localized: "Key refused"), Theme.redText)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.resend) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.resend, shown: $0) })
    }
}
