import SwiftUI

/// Vercel's tab (boards 17–17.2): the latest deploy of each project, a deployment's build log,
/// or a token to connect with.
struct VercelTab: View {
    @ObservedObject var store: VercelStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected:
                VercelConnectCard(store: store)
            case .signedOut(let since):
                IntegrationStateCard(
                    symbol: "powerplug", isProblem: true, title: String(localized: "Vercel signed wisp out"),
                    message: String(
                        localized:
                            "Your token expired or was revoked since \(since.formatted(date: .omitted, time: .shortened)). Paste a new one to see your deploys again."
                    )
                ) {
                    Button("Manage") { manage() }.buttonStyle(SecondaryButtonStyle())
                    // Back to the token field in this tab (board 17.2).
                    Button("Reconnect") {
                        Preferences.shared.addedIntegrations.insert(.vercel)
                        store.disconnect()
                    }
                    .buttonStyle(AccentButtonStyle())
                }
            case .connecting, .connected:
                if let id = store.detailID, let deployment = store.deployments?.first(where: { $0.id == id }) {
                    VercelDetail(store: store, deployment: deployment)
                } else if store.deployments == nil {
                    Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else if store.rows.isEmpty {
                    CenteredStateCard(
                        symbol: WispTab.vercel.symbol, title: String(localized: "No deploys yet"),
                        message: String(localized: "Push to a project on Vercel and it shows up here.")
                    ) {
                        Button("Refresh") { store.refresh() }.buttonStyle(FillButtonStyle(height: 28))
                    }
                } else {
                    list
                }
            }
        }
        .onAppear {
            store.acknowledge()
            store.refresh()
        }
        // A failure that arrives while you look counts as seen.
        .onChange(of: store.watch) { _, _ in store.acknowledge() }
        .onDisappear {
            store.stopWatchingDetail()
            store.detailID = nil
        }
    }

    private var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ForEach(store.rows) { DeployRow(store: store, deployment: $0) }
            }
        }
    }

    private func manage() {
        let navigation = SettingsNavigation.shared
        navigation.page = .integrations
        navigation.openSetup(of: .vercel)
        openSettings()
    }
}

/// On the right of the tab bar: whose deploys, and how many projects (board 17).
struct VercelToolbar: View {
    @ObservedObject var store: VercelStore

    var body: some View {
        if store.status == .connected, let name = store.username {
            Text(String(localized: "\(name) · \(store.rows.count) projects"))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
    }
}

// MARK: - A row

private struct DeployRow: View {
    @ObservedObject var store: VercelStore
    let deployment: VercelDeployment
    @State private var hovered = false

    var body: some View {
        Card {
            HStack(spacing: 12) {
                icon.frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    (Text(verbatim: deployment.project).font(.system(size: 15, weight: .semibold))
                        + Text(verbatim: " · ").font(.system(size: 15)).foregroundColor(Theme.textSecondary)
                        + Text(stateWord).font(.system(size: 15)).foregroundColor(stateColor))
                        .lineLimit(1)
                    Text(verbatim: detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                trailing
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                .strokeBorder(hovered ? Theme.lineStrong : .clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture { store.detailID = deployment.id }
    }

    @ViewBuilder private var icon: some View {
        switch deployment.state {
        case .building: RunSpinner(size: 13)
        case .error: Circle().fill(Theme.badge).frame(width: 8, height: 8)
        case .ready: Circle().fill(Theme.ok).frame(width: 8, height: 8)
        case .queued, .canceled: Circle().fill(Theme.textFaint).frame(width: 8, height: 8)
        }
    }

    private var stateWord: String {
        VercelWords.state(deployment)
    }

    private var stateColor: Color {
        deployment.state == .error ? Theme.redText : Theme.textSecondary
    }

    /// "Preview · feat/trip-split · #52" while it builds, "Production · main · 12 min ago" after.
    private var detail: String {
        var parts = [deployment.environment]
        if let branch = deployment.branch { parts.append(branch) }
        if deployment.state.isUnderway {
            if let pr = deployment.pullRequest { parts.append("#\(pr)") }
        } else {
            parts.append(Elapsed.ago(deployment.readyAt ?? deployment.created))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var trailing: some View {
        HStack(spacing: 12) {
            if deployment.state == .building {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(verbatim: Elapsed.clock(Int(context.date.timeIntervalSince(deployment.started))))
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                }
            }
            switch deployment.state {
            case .queued, .building, .canceled:
                Button("Logs") { store.detailID = deployment.id }
                    .buttonStyle(FillButtonStyle(height: 28))
            case .error:
                Button("Why?") { store.detailID = deployment.id }
                    .buttonStyle(FillButtonStyle(kind: .danger, height: 28))
            case .ready:
                Button("Open") { store.open(deployment) }
                    .buttonStyle(FillButtonStyle(height: 28))
            }
        }
        .fixedSize()
    }
}

enum VercelWords {
    static func state(_ deployment: VercelDeployment) -> String {
        switch deployment.state {
        case .queued: String(localized: "Queued")
        case .building: String(localized: "Building")
        case .error: String(localized: "Failed")
        case .canceled: String(localized: "Canceled")
        case .ready: deployment.isProduction ? String(localized: "Live") : String(localized: "Ready")
        }
    }
}

// MARK: - Detail

/// Takes the tab bar's place while a deployment's detail shows: "website  Production · main".
struct VercelDetailBar: View {
    @ObservedObject var store: VercelStore

    var body: some View {
        let deployment = store.deployments?.first { $0.id == store.detailID }
        DetailBar(
            parent: "", title: deployment?.project ?? "Vercel",
            trailing: deployment.map { [$0.environment, $0.branch].compactMap { $0 }.joined(separator: " · ") } ?? ""
        ) {
            store.detailID = nil
        }
    }
}

private struct VercelDetail: View {
    @ObservedObject var store: VercelStore
    let deployment: VercelDeployment

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                StateLine(text: stateText, color: stateColor)
                facts.padding(.top, 8)
                Spacer(minLength: 10)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Button("Redeploy") { store.redeploy(deployment) }
                            .buttonStyle(FillButtonStyle(kind: .primary))
                            .disabled(store.redeploying.contains(deployment.id) || deployment.state.isUnderway)
                        Button("Commit") { store.openCommit(deployment) }
                            .buttonStyle(FillButtonStyle())
                            .disabled(deployment.commitURL == nil)
                    }
                    Button("Open in browser") { store.openInspector(deployment) }
                        .buttonStyle(FillButtonStyle())
                }
            }
            .frame(width: 196)
            .frame(maxHeight: .infinity, alignment: .top)
            LogCard(
                title: String(localized: "Build log · last lines"),
                trailing: store.actionErrorID == deployment.id ? store.actionError : nil,
                lines: store.detailLog.suffix(8).enumerated().map { index, text in
                    LogCard.Line(id: index, text: text, tone: LogText.tone(of: text))
                },
                empty: deployment.state == .queued
                    ? String(localized: "Waiting for a build machine") : String(localized: "Nothing logged yet"))
        }
        .onAppear { store.watchDetail(deployment.id) }
        .onChange(of: deployment.id) { _, id in store.watchDetail(id) }
        .onChange(of: deployment.state) { _, _ in store.watchDetail(deployment.id) }
        .onDisappear { store.stopWatchingDetail() }
    }

    private var stateText: String {
        switch deployment.state {
        case .error: String(localized: "Build failed")
        case .building: String(localized: "Building")
        case .queued: String(localized: "Queued")
        case .canceled: String(localized: "Canceled")
        case .ready: deployment.isProduction ? String(localized: "Live") : String(localized: "Ready")
        }
    }

    private var stateColor: Color {
        switch deployment.state {
        case .error: Theme.redText
        case .ready: Theme.ok
        case .queued, .building, .canceled: Theme.textPrimary
        }
    }

    private var facts: some View {
        TimelineView(.periodic(from: .now, by: deployment.state == .building ? 1 : 60)) { context in
            FactRows(facts: rows(now: context.date))
        }
    }

    private func rows(now: Date) -> [(String, String)] {
        var rows: [(String, String)] = []
        if let message = deployment.commitMessage { rows.append((String(localized: "Commit"), message)) }
        let seconds = deployment.duration ?? (deployment.state == .building ? now.timeIntervalSince(deployment.started) : nil)
        if let seconds { rows.append((String(localized: "Duration"), Elapsed.clock(Int(seconds)))) }
        if deployment.isProduction {
            rows.append((String(localized: "Live now"), liveNow))
        }
        return rows
    }

    /// Which deploy the production URL serves while this one isn't (or is) it.
    private var liveNow: String {
        deployment.state == .ready ? String(localized: "this deploy") : String(localized: "previous deploy")
    }
}

// MARK: - Connect (board 17.2)

private struct VercelConnectCard: View {
    @ObservedObject var store: VercelStore
    @State private var token = ""
    @State private var checking = false
    @State private var problem: String?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Connect Vercel").font(.system(size: 15, weight: .semibold))
                Text(
                    problem
                        ?? String(
                            localized:
                                "Create a token in your Vercel account settings and paste it here. It is stored in your Keychain on this Mac only."
                        )
                )
                .font(.system(size: 12.5))
                .foregroundStyle(problem == nil ? Theme.textSecondary : Theme.redText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                HStack(spacing: 8) {
                    SecureField(String(localized: "Paste token"), text: $token)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous).fill(Theme.panel))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                                .strokeBorder(Theme.lineStrong, lineWidth: 1)
                        )
                        .onSubmit(connect)
                    Button(checking ? String(localized: "Checking…") : String(localized: "Connect"), action: connect)
                        .buttonStyle(FillButtonStyle(kind: .primary, height: 28))
                        .frame(width: 82)
                        .disabled(checking || token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Get token") { NSWorkspace.shared.open(URL(string: VercelLinks.tokens)!) }
                        .buttonStyle(FillButtonStyle(height: 28))
                        .frame(width: 92)
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func connect() {
        let entered = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty, !checking else { return }
        checking = true
        problem = nil
        Task {
            let check = await store.connect(token: entered)
            checking = false
            switch check {
            case .accepted:
                token = ""
                Preferences.shared.addedIntegrations.insert(.vercel)
            case .rejected:
                problem = String(localized: "Vercel rejected this token. Check that it hasn't expired and paste it again.")
            case .unreachable:
                problem = String(localized: "Couldn't reach Vercel. Check your connection and try again.")
            }
        }
    }
}
