import AppKit
import Combine

/// Containers and Compose projects from the Docker engine on this Mac.
///
/// Nothing polls. While the engine runs, one connection listens to its event stream (like
/// IMAP IDLE) and the list is read again after an event. When the engine isn't running, wisp
/// asks again only when the tab opens, after waking, or after *Start OrbStack*.
@MainActor
final class DockerStore: ObservableObject {
    static let shared = DockerStore()

    enum Engine: Equatable {
        /// Docker isn't added in Settings → Integrations.
        case off
        case connecting
        case running
        case notRunning
    }

    @Published private(set) var engine: Engine = .off
    @Published private(set) var containers: [DockerContainer] = []
    @Published private(set) var projects: [DockerProject] = []
    @Published private(set) var tracker = DockerTracker()
    /// What the closed notch may show, already filtered by the switches below.
    @Published private(set) var alerts: [DockerCompact] = []
    /// The source in use; `nil` while none is found.
    @Published private(set) var source: DockerSource?
    /// Containers with an action under way (start, stop, restart).
    @Published private(set) var busy: Set<String> = []
    /// The last action that failed, shown in the tab until the next one.
    @Published private(set) var actionError: String?

    /// The container the tab shows in detail; `nil` is the overview.
    @Published var detailID: String?
    @Published private(set) var detailLogs: [DockerLogLine] = []
    @Published private(set) var detailTimes: (started: Date?, finished: Date?) = (nil, nil)
    @Published private(set) var detailUsage: (cpu: Double?, memory: Double?) = (nil, nil)

    /// `nil` picks the first engine found.
    @Published var sourceChoice: DockerSource? {
        didSet {
            UserDefaults.standard.set(sourceChoice?.rawValue, forKey: Key.source)
            guard engine != .off, oldValue != sourceChoice else { return }
            reconnect()
        }
    }

    @Published var notifyCrash: Bool {
        didSet {
            UserDefaults.standard.set(notifyCrash, forKey: Key.notifyCrash)
            publishAlerts()
        }
    }
    @Published var notifyUnhealthy: Bool {
        didSet {
            UserDefaults.standard.set(notifyUnhealthy, forKey: Key.notifyUnhealthy)
            publishAlerts()
        }
    }
    @Published var notifyStarting: Bool {
        didSet {
            UserDefaults.standard.set(notifyStarting, forKey: Key.notifyStarting)
            publishAlerts()
        }
    }

    /// A container crashed and may peek (the switch is on).
    var onCrash: (DockerCrash) -> Void = { _ in }

    var running: Int { containers.filter(\.isRunning).count }

    private var client: DockerClient?
    private var stream: DockerStream?
    /// Which stream is the current one: events and the end of an older one are ignored.
    private var streamID: UUID?
    private var refreshWork: DispatchWorkItem?
    private var startingWork: DispatchWorkItem?
    private var retry: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?

    private enum Key {
        static let source = "dockerSource"
        static let notifyCrash = "dockerNotifyCrash"
        static let notifyUnhealthy = "dockerNotifyUnhealthy"
        static let notifyStarting = "dockerNotifyStarting"
    }

    init() {
        let defaults = UserDefaults.standard
        sourceChoice = defaults.string(forKey: Key.source).flatMap(DockerSource.init(rawValue:))
        notifyCrash = defaults.object(forKey: Key.notifyCrash) as? Bool ?? true
        notifyUnhealthy = defaults.object(forKey: Key.notifyUnhealthy) as? Bool ?? true
        notifyStarting = defaults.object(forKey: Key.notifyStarting) as? Bool ?? true
    }

    /// The sources whose socket exists on this Mac.
    var detectedSources: [DockerSource] {
        DockerSource.allCases.filter { FileManager.default.fileExists(atPath: $0.socketPath) }
    }

    // MARK: - Connection

    /// Docker was added: start listening.
    func start() {
        guard engine == .off else { return }
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkAgain() }
            }
        }
        connect()
    }

    /// Docker was removed: stop everything.
    func stop() {
        disconnectStream()
        retry?.cancel()
        stopWatchingDetail()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        engine = .off
        clear()
    }

    /// The tab opened, or the Mac woke: a stopped engine may run now.
    func checkAgain() {
        switch engine {
        case .notRunning: connect()
        case .running: scheduleRefresh(after: 0)
        case .off, .connecting: break
        }
    }

    private func reconnect() {
        disconnectStream()
        clear()
        connect()
    }

    private func connect() {
        let found = sourceChoice ?? DockerSource.detect { FileManager.default.fileExists(atPath: $0) }
        source = found
        guard let found, FileManager.default.fileExists(atPath: found.socketPath) else {
            engine = .notRunning
            return
        }
        let client = DockerClient(socketPath: found.socketPath)
        self.client = client
        if engine != .running { engine = .connecting }
        Task {
            do {
                let list = try await client.containers()
                guard self.client?.socketPath == client.socketPath, self.engine != .off else { return }
                retry?.cancel()
                engine = .running
                apply(list)
                listen(client)
            } catch {
                guard self.client?.socketPath == client.socketPath, self.engine != .off else { return }
                engine = .notRunning
                clear()
            }
        }
    }

    private func listen(_ client: DockerClient) {
        stream?.cancel()
        let id = UUID()
        streamID = id
        stream = client.events(
            onEvent: { event in
                Task { @MainActor in DockerStore.shared.handle(event, from: id) }
            },
            onEnd: {
                Task { @MainActor in DockerStore.shared.streamEnded(id) }
            })
    }

    private func disconnectStream() {
        stream?.cancel()
        stream = nil
        streamID = nil
        refreshWork?.cancel()
        startingWork?.cancel()
        client = nil
    }

    /// The engine quit (or was switched): ask again only when there is a reason to.
    private func streamEnded(_ id: UUID) {
        // A stream that was cancelled or replaced (another source) ends too: that's no news.
        guard id == streamID, engine == .running else { return }
        // The engine may still be there and only the stream dropped; one quick look.
        connectAfterDrop()
    }

    private func connectAfterDrop() {
        stream?.cancel()
        stream = nil
        streamID = nil
        guard let client else { return }
        Task {
            let list = try? await client.containers()
            // Switched source or removed meanwhile: the new connection takes care of itself.
            guard self.client?.socketPath == client.socketPath, self.stream == nil else { return }
            if let list, self.engine == .running {
                apply(list)
                listen(client)
            } else if self.engine == .running {
                engine = .notRunning
                clear()
            }
        }
    }

    private func clear() {
        containers = []
        projects = []
        tracker = DockerTracker()
        detailID = nil
        publishAlerts()
    }

    // MARK: - Events

    private func handle(_ event: DockerEvent, from id: UUID) {
        guard id == streamID, engine == .running, !event.action.hasPrefix("exec_") else { return }
        var tracker = self.tracker
        let crash = tracker.handle(event)
        self.tracker = tracker
        if let crash { report(crash) }
        scheduleRefresh(after: 0.3)
    }

    private func report(_ crash: DockerCrash) {
        guard let client else { return }
        Task {
            let lines = (try? await client.logs(crash.containerID, tail: 40)) ?? []
            var crash = crash
            crash.reason = LogText.reason(in: lines.map(\.text))
            tracker.setReason(crash.reason, for: crash.containerID)
            if notifyCrash { onCrash(crash) }
        }
    }

    private func scheduleRefresh(after delay: TimeInterval) {
        refreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        refreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func refresh() {
        guard let client, engine == .running else { return }
        Task {
            guard let list = try? await client.containers(), self.client?.socketPath == client.socketPath else { return }
            apply(list)
        }
    }

    private func apply(_ list: [DockerContainer]) {
        containers = list
        projects = DockerParser.projects(list)
        var tracker = self.tracker
        tracker.update(with: list, now: Date())
        self.tracker = tracker
        if let detailID, !list.contains(where: { $0.id == detailID }) { self.detailID = nil }
        publishAlerts()
        // A project that is starting without events (no health check) ends by its own limit.
        startingWork?.cancel()
        if !tracker.starting.isEmpty {
            let work = DispatchWorkItem { [weak self] in self?.refresh() }
            startingWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + DockerTracker.startingLimit + 1, execute: work)
        }
    }

    private func publishAlerts() {
        let all = engine == .running ? tracker.compacts(containers: containers) : []
        alerts = all.filter { compact in
            switch compact {
            case .crashed: notifyCrash
            case .unhealthy: notifyUnhealthy
            case .starting: notifyStarting
            }
        }
    }

    /// You looked at the tab: the closed notch stops counting what is there now.
    func acknowledge() {
        guard engine == .running else { return }
        var tracker = self.tracker
        tracker.acknowledge()
        guard tracker != self.tracker else { return }
        self.tracker = tracker
        publishAlerts()
    }

    // MARK: - Actions (each only after a click)

    func restart(_ container: DockerContainer) {
        perform(on: [container]) { client, id in try await client.restart(id) }
    }

    func start(_ project: DockerProject) {
        perform(on: project.containers) { client, id in try await client.start(id) }
    }

    func stop(_ project: DockerProject) {
        perform(on: project.containers.filter(\.isRunning)) { client, id in try await client.stop(id) }
    }

    private func perform(on targets: [DockerContainer], _ action: @escaping @Sendable (DockerClient, String) async throws -> Void) {
        guard let client, !targets.isEmpty else { return }
        let ids = targets.map(\.id)
        busy.formUnion(ids)
        actionError = nil
        Task {
            var failure: String?
            await withTaskGroup(of: String?.self) { group in
                for id in ids {
                    group.addTask {
                        do {
                            try await action(client, id)
                            return nil
                        } catch DockerError.status(_, let message) {
                            return Self.message(from: message)
                        } catch {
                            return String(localized: "Docker didn't answer.")
                        }
                    }
                }
                for await result in group where result != nil { failure = result }
            }
            busy.subtract(ids)
            actionError = failure
            scheduleRefresh(after: 0)
        }
    }

    /// The engine answers errors as `{"message": "…"}`.
    nonisolated private static func message(from body: String) -> String {
        struct Answer: Decodable { let message: String }
        return (try? JSONDecoder().decode(Answer.self, from: Data(body.utf8)))?.message ?? body
    }

    /// Starts the engine's app (OrbStack, Docker Desktop) and keeps looking for a minute.
    func startEngine() {
        guard let source = engineApp, let bundleID = source.bundleID,
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        retry?.cancel()
        retry = Task { [weak self] in
            for _ in 0..<30 {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                switch self.engine {
                case .running, .off: return
                // An attempt is still under way: look again in two seconds.
                case .connecting: continue
                case .notRunning: self.connect()
                }
            }
        }
    }

    /// The app that can start the engine: the chosen source's, or else the first one installed.
    var engineApp: DockerSource? {
        func installed(_ source: DockerSource) -> Bool {
            source.bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) } != nil
        }
        if let chosen = sourceChoice ?? source { return installed(chosen) ? chosen : nil }
        return DockerSource.allCases.first(where: installed)
    }

    func openPort(_ port: Int) {
        if let url = URL(string: "http://localhost:\(port)") { NSWorkspace.shared.open(url) }
    }

    func openFolder(_ project: DockerProject) {
        guard let folder = project.containers.compactMap(\.workingDir).first else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: folder, isDirectory: true))
    }

    /// A shell in the container, in Terminal. The `docker` command comes from your own PATH.
    func openShell(_ container: DockerContainer) {
        runInTerminal(
            "docker exec -it \(container.id) sh -c 'command -v bash >/dev/null && exec bash || exec sh'",
            title: "shell-\(container.displayName)")
    }

    /// `docker logs -f` in Terminal: everything, as it comes.
    func openFullLogs(_ container: DockerContainer) {
        runInTerminal("docker logs -f --tail 500 \(container.id)", title: "logs-\(container.displayName)")
    }

    /// A `.command` file opens in Terminal without asking for Automation access.
    private func runInTerminal(_ command: String, title: String) {
        guard let source else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-docker", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safe = title.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        let file = folder.appendingPathComponent("\(safe).command")
        let script = """
            #!/bin/zsh -l
            export DOCKER_HOST='unix://\(source.socketPath)'
            clear
            \(command)

            """
        do {
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
        } catch {
            actionError = String(localized: "Couldn't open Terminal.")
        }
    }

    // MARK: - Detail

    /// While a container's detail is on screen: its last lines, times and usage every 3 s.
    func watchDetail(_ id: String) {
        detailTask?.cancel()
        detailLogs = []
        detailTimes = (nil, nil)
        detailUsage = (nil, nil)
        guard let client else { return }
        detailTask = Task { [weak self] in
            if let times = try? await client.times(id) { self?.detailTimes = times }
            while !Task.isCancelled {
                if let lines = try? await client.logs(id, tail: 30), !Task.isCancelled { self?.detailLogs = lines }
                let running = self?.containers.first { $0.id == id }?.isRunning ?? false
                if running, let usage = try? await client.usage(id), !Task.isCancelled {
                    self?.detailUsage = usage
                } else if !running {
                    self?.detailUsage = (nil, nil)
                }
                if let times = try? await client.times(id), !Task.isCancelled { self?.detailTimes = times }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func stopWatchingDetail() {
        detailTask?.cancel()
        detailTask = nil
    }
}
