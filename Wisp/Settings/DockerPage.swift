import SwiftUI

/// Settings → Docker: which engine wisp talks to, and what may reach the notch.
struct DockerPage: View {
    @ObservedObject var store: DockerStore

    var body: some View {
        SettingsPage(
            title: "Docker",
            note: String(
                localized:
                    "wisp listens to the engine's own event stream on this Mac and doesn't poll. Nothing is sent anywhere.")
        ) {
            SettingsGroup(header: String(localized: "Source")) {
                SettingsRow(
                    title: String(localized: "Automatic"),
                    subtitle: {
                        Text(automaticSubtitle)
                    },
                    trailing: {
                        check(store.sourceChoice == nil) { store.sourceChoice = nil }
                    })
                ForEach(DockerSource.allCases) { source in
                    SettingsRow(
                        title: source.name,
                        subtitle: {
                            Text(verbatim: abbreviated(source.socketPath))
                                .font(.system(size: 11.5, design: .monospaced))
                        },
                        trailing: {
                            HStack(spacing: 10) {
                                if store.detectedSources.contains(source) {
                                    SettingsStatus(text: String(localized: "Found"), color: Theme.ok)
                                }
                                check(store.sourceChoice == source) { store.sourceChoice = source }
                            }
                        })
                }
            }

            SettingsGroup(header: String(localized: "Notifications in the notch")) {
                SettingsToggle(
                    String(localized: "Container crashed"),
                    subtitle: String(localized: "A peek with the error, and a red count until you've looked"),
                    isOn: $store.notifyCrash)
                SettingsToggle(
                    String(localized: "Container unhealthy"), subtitle: String(localized: "An orange count while its health check fails"),
                    isOn: $store.notifyUnhealthy)
                SettingsToggle(
                    String(localized: "Compose project starting"),
                    subtitle: String(localized: "How many of its containers are ready"), isOn: $store.notifyStarting)
            }
        }
    }

    private var automaticSubtitle: String {
        guard let found = store.detectedSources.first else { return String(localized: "No engine found yet") }
        return String(localized: "Uses \(found.name), the first one found")
    }

    private func abbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func check(_ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(selected ? Color.accentColor : Theme.textFaint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(selected ? "Selected" : "Select"))
    }
}
