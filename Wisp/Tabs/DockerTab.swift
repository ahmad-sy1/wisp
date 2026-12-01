import SwiftUI

/// Docker's tab (boards *Docker-tab · overzicht*, *container-detail*, *Docker staat uit*):
/// one card per Compose project, a container's detail, or the engine that isn't running.
struct DockerTab: View {
    @ObservedObject var store: DockerStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.engine {
            case .off, .notRunning:
                notRunning
            case .connecting:
                Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
            case .running:
                if let id = store.detailID, let container = store.containers.first(where: { $0.id == id }) {
                    DockerDetail(store: store, container: container)
                } else {
                    overview
                }
            }
        }
        .onAppear {
            store.checkAgain()
            store.acknowledge()
        }
        // Whatever turns up while you look counts as seen.
        .onChange(of: store.tracker) { _, _ in store.acknowledge() }
        .onDisappear {
            store.stopWatchingDetail()
            store.detailID = nil
        }
    }

    // MARK: - Not running

    private var notRunning: some View {
        CenteredStateCard(
            symbol: WispTab.docker.symbol,
            title: String(localized: "Docker isn't running"),
            message: store.detectedSources.isEmpty && store.engineApp == nil
                ? String(localized: "wisp found no Docker engine on this Mac.")
                : String(localized: "wisp checks again when you open this tab.")
        ) {
            if let app = store.engineApp {
                Button(String(localized: "Start \(app.name)")) { store.startEngine() }
                    .buttonStyle(FillButtonStyle(kind: .primary, height: 28))
            }
            Button("Choose source") { chooseSource() }
                .buttonStyle(FillButtonStyle(kind: .secondary, height: 28))
        }
    }

    private func chooseSource() {
        SettingsNavigation.shared.page = .docker
        openSettings()
    }

    // MARK: - Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Projects").font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 8)
                if let error = store.actionError {
                    Text(verbatim: error)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.redText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
            if store.projects.isEmpty {
                Card {
                    VStack(spacing: 4) {
                        Text("No containers yet").font(.system(size: 14, weight: .semibold))
                        Text("Start a Compose project and it shows up here.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if store.projects.count <= 3 {
                HStack(spacing: 10) {
                    ForEach(store.projects) { ProjectCard(store: store, project: $0) }
                }
            } else {
                // More than three: they scroll sideways inside the panel.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.projects) { ProjectCard(store: store, project: $0).frame(width: 184) }
                    }
                }
            }
        }
    }

    private var summary: String {
        let name = store.source?.name ?? "Docker"
        return String(localized: "\(name) · \(store.running) of \(store.containers.count) running")
    }
}

// MARK: - Project card

private struct ProjectCard: View {
    @ObservedObject var store: DockerStore
    let project: DockerProject
    @State private var hovered = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: project.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    count
                }
                Text(verbatim: project.detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.top, 2)
                Spacer(minLength: 6)
                HStack(spacing: 6) {
                    ForEach(project.containers.prefix(10)) { container in
                        ContainerDot(container: container, troubled: project.troubled.contains(container))
                            .onTapGesture { store.detailID = container.id }
                            .help(container.displayName)
                    }
                }
                Spacer(minLength: 6)
                actions
            }
            .padding(.horizontal, 13)
            .padding(.top, 13)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                .strokeBorder(hovered ? Theme.lineStrong : .clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        // The card opens what matters most in it: a container in trouble, or the first.
        .onTapGesture { store.detailID = (project.troubled.first ?? project.containers.first)?.id }
    }

    @ViewBuilder private var count: some View {
        if project.condition == .stopped {
            Text("Stopped").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
        } else {
            Text(verbatim: "\(project.running)/\(project.total)")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(project.condition == .problem ? Theme.redText : Theme.textSecondary)
        }
    }

    private var isBusy: Bool { project.containers.contains { store.busy.contains($0.id) } }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 8) {
            switch project.condition {
            case .stopped:
                Button("Start") { store.start(project) }
                    .buttonStyle(FillButtonStyle(kind: .primary))
            case .problem:
                if let broken = project.troubled.first {
                    Button(String(localized: "Restart \(broken.displayName)")) { store.restart(broken) }
                        .buttonStyle(FillButtonStyle(kind: .danger))
                }
                stopButton
            case .running:
                if let port = project.port {
                    Button(String(localized: "Open :\(String(port))")) { store.openPort(port) }
                        .buttonStyle(FillButtonStyle())
                } else {
                    Button("Open folder") { store.openFolder(project) }
                        .buttonStyle(FillButtonStyle())
                        .disabled(project.containers.allSatisfy { $0.workingDir == nil })
                }
                stopButton
            }
        }
        .disabled(isBusy)
        .overlay {
            if isBusy { ProgressView().controlSize(.small) }
        }
    }

    private var stopButton: some View {
        SquareButton(symbol: "stop.fill", label: String(localized: "Stop \(project.name)")) { store.stop(project) }
    }
}

private struct ContainerDot: View {
    let container: DockerContainer
    let troubled: Bool

    var body: some View {
        Group {
            if container.isRunning || troubled {
                Circle().fill(color)
            } else {
                Circle().strokeBorder(Theme.textFaint, lineWidth: 1.5)
            }
        }
        .frame(width: 9, height: 9)
        .frame(width: 13, height: 13)
        .contentShape(Rectangle())
    }

    private var color: Color {
        if container.health == .unhealthy { return Theme.warning }
        if troubled { return Theme.badge }
        if container.health == .starting || container.state == .restarting { return Theme.textFaint }
        return Theme.ok
    }
}

// MARK: - Detail

/// Takes the tab bar's place while a container's detail shows.
struct DockerDetailBar: View {
    @ObservedObject var store: DockerStore

    var body: some View {
        let container = store.containers.first { $0.id == store.detailID }
        DetailBar(parent: container?.project ?? "Docker", title: container?.displayName ?? "") {
            store.detailID = nil
        }
    }
}

private struct DockerDetail: View {
    @ObservedObject var store: DockerStore
    let container: DockerContainer

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                StateLine(text: stateText, color: stateColor)
                FactRows(facts: facts).padding(.top, 8)
                Spacer(minLength: 10)
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Button(container.isRunning ? "Restart" : "Start") { store.restart(container) }
                            .buttonStyle(FillButtonStyle(kind: .primary))
                            .disabled(store.busy.contains(container.id))
                        Button("Shell") { store.openShell(container) }
                            .buttonStyle(FillButtonStyle())
                            .disabled(!container.isRunning)
                    }
                    GridRow {
                        if let port = container.ports.first {
                            Button(String(localized: "Open :\(String(port.host))")) { store.openPort(port.host) }
                                .buttonStyle(FillButtonStyle())
                        } else {
                            Button("Open folder") {
                                if let project = store.projects.first(where: { $0.containers.contains(container) }) {
                                    store.openFolder(project)
                                }
                            }
                            .buttonStyle(FillButtonStyle())
                            .disabled(container.workingDir == nil)
                        }
                        Button("Full logs") { store.openFullLogs(container) }
                            .buttonStyle(FillButtonStyle())
                    }
                }
            }
            .frame(width: 196)
            .frame(maxHeight: .infinity, alignment: .top)
            LogCard(title: String(localized: "Logs"), trailing: usage, lines: lines)
        }
        .onAppear { store.watchDetail(container.id) }
        .onChange(of: container.id) { _, id in store.watchDetail(id) }
        // Back to the overview: stop reading this container's logs and usage.
        .onDisappear { store.stopWatchingDetail() }
    }

    private var stateText: String {
        switch container.state {
        case .running:
            switch container.health {
            case .healthy: return String(localized: "Running · healthy")
            case .unhealthy: return String(localized: "Running · unhealthy")
            case .starting: return String(localized: "Running · starting")
            case .none: return String(localized: "Running")
            }
        case .restarting: return String(localized: "Restarting")
        case .paused: return String(localized: "Paused")
        case .created: return String(localized: "Created")
        case .exited, .dead, .removing:
            if let code = container.exitCode { return String(localized: "Exited · code \(code)") }
            return String(localized: "Exited")
        }
    }

    private var stateColor: Color {
        if container.isRunning { return container.health == .unhealthy ? Theme.warning : Theme.ok }
        return (container.exitCode ?? 0) != 0 ? Theme.redText : Theme.textSecondary
    }

    private var facts: [(String, String)] {
        var facts = [(String(localized: "Image"), container.image)]
        if let port = container.ports.first {
            facts.append((String(localized: "Port"), "\(port.host) → \(port.container)"))
        }
        if container.isRunning, let started = store.detailTimes.started {
            facts.append((String(localized: "Up"), Elapsed.span(started)))
        } else if !container.isRunning, let finished = store.detailTimes.finished {
            facts.append((String(localized: "Stopped"), Elapsed.ago(finished)))
        }
        return facts
    }

    private var usage: String {
        let cpu = store.detailUsage.cpu.map { String(format: "%.0f%%", $0) } ?? "—"
        let memory =
            store.detailUsage.memory.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .memory) }
            ?? "—"
        return "CPU \(cpu) · RAM \(memory)"
    }

    private var lines: [LogCard.Line] {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return store.detailLogs.suffix(8).enumerated().map { index, line in
            let time = line.time.map { formatter.string(from: $0) + " " } ?? ""
            return LogCard.Line(id: index, text: time + line.text, tone: DockerLogs.tone(of: line.text))
        }
    }
}
