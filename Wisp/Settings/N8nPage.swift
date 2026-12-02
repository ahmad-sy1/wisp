import SwiftUI

/// Settings → n8n (board 23's build): the API key with *Test*, where n8n runs, the Home tile and
/// the failed-run status.
struct N8nPage: View {
    @ObservedObject var store: N8nStore
    @ObservedObject private var prefs = Preferences.shared
    @State private var serverText = ""

    var body: some View {
        KeyedSettingsPage(
            title: "n8n",
            subtitle: String(localized: "Read-only. wisp never runs, changes or deletes a workflow."),
            status: status,
            keyLabel: String(localized: "API key"),
            keyPrompt: String(localized: "From Settings → n8n API"),
            help: String(
                localized:
                    "Create in n8n → Settings → n8n API. Test checks the key against the server below. Stored in the Keychain on this Mac only."
            ),
            hasStoredKey: store.hasKey,
            test: { await store.test($0, server: serverText) },
            disconnect: { store.disconnect() },
            toggles: {
                HStack(spacing: 12) {
                    Text("Server").font(.system(size: 13.5))
                    TextField(
                        String(localized: "Server"), text: $serverText, prompt: Text(verbatim: N8nStore.defaultServer)
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 17)
                .frame(height: 38)
                KeyedCheckRow(String(localized: "Show tile on Home"), isOn: homeTile)
                KeyedCheckRow(String(localized: "Failed runs in closed notch"), isOn: $store.notifyFailures)
            }
        )
        .onAppear {
            serverText = store.server.absoluteString
            store.acknowledge()
        }
    }

    private var status: (text: String, color: Color)? {
        switch store.status {
        case .notConnected: nil
        case .connecting: (String(localized: "Checking…"), Theme.textSecondary)
        case .connected:
            store.isReachable == false
                ? (String(localized: "Not reachable"), Theme.redText) : (String(localized: "Connected"), Theme.ok)
        case .rejected: (String(localized: "Key refused"), Theme.redText)
        }
    }

    private var homeTile: Binding<Bool> {
        Binding(
            get: { (prefs.homeLayout ?? .standard).items.contains(.n8n) },
            set: { prefs.homeLayout = (prefs.homeLayout ?? .standard).setting(.n8n, shown: $0) })
    }
}
