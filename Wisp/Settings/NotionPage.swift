import SwiftUI

/// Settings → Notion (board 23's build): the internal integration secret with *Test* and the
/// Home tile. Notion has no closed-notch status (board 22), so it never asks in the background.
struct NotionPage: View {
    @ObservedObject var store: NotionStore
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        KeyedSettingsPage(
            title: "Notion",
            subtitle: String(localized: "Read-only. wisp never creates, changes or deletes a page."),
            status: status,
            keyLabel: String(localized: "Internal integration secret"),
            keyPrompt: "ntn_…",
            help: String(
                localized:
                    "Create an internal integration at notion.so/profile/integrations with Read content, then share pages with it (••• → Connections). Stored in the Keychain on this Mac only."
            ),
            note: String(localized: "Checks only while the tab or the Home tile shows: nothing runs while the notch is closed."),
            hasStoredKey: store.hasKey,
            test: { await store.test($0) },
            disconnect: { store.disconnect() },
            toggles: {
                KeyedCheckRow(String(localized: "Show tile on Home"), isOn: homeTile)
            }
        )
    }

    private var status: (text: String, color: Color)? {
        switch store.status {
        case .notConnected: nil
        case .connecting: (String(localized: "Checking…"), Theme.textSecondary)
        case .connected:
            (store.workspace.map { String(localized: "Connected · \($0)") } ?? String(localized: "Connected"), Theme.ok)
        case .rejected: (String(localized: "Key refused"), Theme.redText)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.notion) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.notion, shown: $0) })
    }
}
