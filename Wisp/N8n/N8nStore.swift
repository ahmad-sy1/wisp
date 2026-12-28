import AppKit
import Combine

/// n8n's workflows and today's runs, read from your own server with an API key from the
/// Keychain. Asked every minute while the tab or the Home tile shows, every 5 minutes in the
/// background only while failed runs may reach the closed notch, and never while the Mac
/// sleeps or is locked.
@MainActor
final class N8nStore: ObservableObject {
    static let shared = N8nStore()
    static let defaultServer = "http://localhost:5678"

    @Published private(set) var status: KeyedServiceStatus = .notConnected
    /// Where n8n runs; not a secret, so it lives in UserDefaults.
    @Published private(set) var server: URL
    /// The server answered the last time (*Running*); `nil` before the first answer.
    @Published private(set) var isReachable: Bool?
    @Published private(set) var workflows: [N8nWorkflow]?
    @Published private(set) var executions: [N8nExecution] = []
    /// More runs today than wisp reads: the counts show as *500+*.
    @Published private(set) var isCut = false
    @Published private(set) var failures: [String: N8nFailure] = [:]
    @Published private(set) var lastSync: Date?
    @Published private(set) var newFailures: [N8nExecution] = []

    /// Failed runs on the closed notch until you've looked (on by default).
    @Published var notifyFailures: Bool {
        didSet {
            UserDefaults.standard.set(notifyFailures, forKey: Key.notifyFailures)
            settingsChanged()
        }
    }

    @Published private(set) var failureAlert = false

    var hasKey: Bool { status.hasKey }

    func summary(now: Date = Date()) -> N8nSummary {
        N8nSummary(workflows: workflows ?? [], executions: executions, now: now)
    }

    private let transport = URLSessionTransport()
    private var client: N8nClient?
    private var watch = N8nWatch()
    private lazy var poller = KeyedPoller { [weak self] in await self?.sync() }
    /// Runs whose reason was asked for, found or not: the full run data is fetched once.
    private var askedWhy: Set<String> = []
    private var subscriptions: Set<AnyCancellable> = []

    private enum Key {
        static let key = "n8n-key"
        static let server = "n8nServer"
        static let seen = "n8nSeenFailures"
        static let rejectedSince = "n8nRejectedSince"
        static let notifyFailures = "n8nNotifyFailures"
        static let tabPlaced = "n8nTabPlaced"
    }

    private init() {
        notifyFailures = UserDefaults.standard.object(forKey: Key.notifyFailures) as? Bool ?? true
        server =
            UserDefaults.standard.string(forKey: Key.server).flatMap(N8nServer.normalized)
            ?? N8nServer.normalized(Self.defaultServer)!
    }

    func start() {
        poller.start()
        guard let key = Keychain.get(Key.key) else { return }
        client = N8nClient(server: server, key: key, transport: transport)
        watch.seen = UserDefaults.standard.stringArray(forKey: Key.seen).map(Set.init)
        if let since = UserDefaults.standard.object(forKey: Key.rejectedSince) as? Date {
            status = .rejected(since: since)
            return
        }
        // Accepted before: connected until n8n says otherwise.
        status = .connected
        poller.setHasKey(true)
        settingsChanged()
    }

    // MARK: - Key and server

    /// *Test* in Settings: checks the server with what was typed (or the stored key) and stores
    /// both when n8n accepts them.
    func test(_ typed: String, server text: String) async -> KeyTestResult {
        guard let address = N8nServer.normalized(text) else {
            return .failed(String(localized: "That isn't a web address. Try http://localhost:5678."))
        }
        let key = typed.isEmpty ? (Keychain.get(Key.key) ?? "") : typed
        let candidate = N8nClient(server: address, key: key, transport: transport)
        let count: Int
        do {
            count = try await candidate.workflows().count
        } catch KeyedServiceError.rejected {
            return .failed(String(localized: "n8n refused this key. Create a new one under Settings → n8n API."))
        } catch {
            return .failed(String(localized: "No n8n at \(N8nServer.label(address)). Is it running?"))
        }
        if !typed.isEmpty || status != .connected || address != server { store(key, server: address) }
        return .works(
            count == 1 ? String(localized: "The key works · 1 workflow") : String(localized: "The key works · \(count) workflows"))
    }

    private func store(_ key: String, server address: URL) {
        let first = !hasKey
        let moved = address != server
        Keychain.set(key, for: Key.key)
        UserDefaults.standard.removeObject(forKey: Key.rejectedSince)
        UserDefaults.standard.set(address.absoluteString, forKey: Key.server)
        server = address
        client = N8nClient(server: address, key: key, transport: transport)
        if first || moved {
            workflows = nil
            executions = []
            isCut = false
            failures = [:]
            askedWhy = []
            watch = N8nWatch()
            UserDefaults.standard.removeObject(forKey: Key.seen)
        }
        if first { placeTabOnce() }
        // *Test* just proved the key works.
        status = .connected
        isReachable = true
        poller.setHasKey(true)
        poller.askNow()
        settingsChanged()
    }

    func disconnect() {
        client = nil
        Keychain.remove(Key.key)
        for key in [Key.seen, Key.rejectedSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        isReachable = nil
        workflows = nil
        executions = []
        isCut = false
        failures = [:]
        askedWhy = []
        newFailures = []
        watch = N8nWatch()
        lastSync = nil
        poller.setHasKey(false)
        publishAlerts()
    }

    // MARK: - Asking

    func setVisible(_ visible: Bool, by watcher: String) { poller.setVisible(visible, by: watcher) }

    func refresh() { poller.askNow() }

    private func sync() async {
        guard let client else { return }
        do {
            async let flows = client.workflows()
            async let runs = client.executions(since: Calendar.current.startOfDay(for: Date()))
            let (list, (history, cut)) = try await (flows, runs)
            guard self.client?.key == client.key, self.client?.server == client.server else { return }
            status = .connected
            isReachable = true
            lastSync = Date()
            workflows = list
            executions = history
            isCut = cut
            var watch = self.watch
            newFailures = watch.newFailures(in: history)
            self.watch = watch
            saveSeen()
            publishAlerts()
            // Why each shown failure happened, asked once per run; again next time when n8n didn't answer.
            let shown = N8nSummary(workflows: list, executions: history, now: Date()).rows.map(\.last)
            for run in shown where run.status == .failed && !askedWhy.contains(run.id) {
                let answer: Result<N8nFailure?, any Error>
                do { answer = .success(try await client.failure(of: run)) } catch { answer = .failure(error) }
                // Another server meanwhile: run IDs restart at 1 there, so this answer isn't theirs.
                guard self.client?.server == client.server, self.client?.key == client.key else { return }
                if case .success(let failure) = answer {
                    askedWhy.insert(run.id)
                    if let failure { failures[run.id] = failure }
                }
            }
        } catch KeyedServiceError.rejected {
            guard self.client?.key == client.key else { return }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.rejectedSince)
            status = .rejected(since: since)
            poller.setHasKey(false)
            publishAlerts()
        } catch {
            // n8n isn't running (or the network is down): say so and try again later.
            isReachable = false
        }
    }

    /// You looked (the tab, the Home tile, Settings → n8n, or a click on the status while the
    /// tab is off): the failures aren't news any more.
    func acknowledge() {
        guard !newFailures.isEmpty else { return }
        watch.acknowledge(executions)
        saveSeen()
        newFailures = []
        publishAlerts()
    }

    private func saveSeen() {
        UserDefaults.standard.set(watch.seen.map { Array($0) }, forKey: Key.seen)
    }

    private func settingsChanged() {
        poller.setWantsBackground(hasKey && notifyFailures)
        publishAlerts()
    }

    private func publishAlerts() {
        failureAlert = status == .connected && notifyFailures && !newFailures.isEmpty
    }

    func openEditor() {
        NSWorkspace.shared.open(server)
    }

    // MARK: - The rest of wisp

    /// The tab exists once n8n is added or has a key, switched off the first time; failed runs
    /// go to the closed notch.
    func attach(to notch: NotchController) {
        let prefs = Preferences.shared
        $status.map(\.hasKey)
            .combineLatest(prefs.$addedIntegrations.map { $0.contains(.n8n) })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available { prefs.unavailableTabs.remove(.n8n) } else { prefs.unavailableTabs.insert(.n8n) }
            }
            .store(in: &subscriptions)
        $failureAlert
            .removeDuplicates()
            .combineLatest(prefs.$hiddenTabs.map { !$0.contains(.n8n) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { failed, tabOn in
                notch.report(.workflowFailed, failed ? .status(StatusWings(n8nFailedOn: tabOn ? .n8n : .home)) : nil)
            }
            .store(in: &subscriptions)
        // With the tab off, a click on the status opens Home: that click is looking.
        notch.onStatusTap { [weak self] tapped in
            guard let self, tapped.tab != .n8n, self.failureAlert else { return }
            if StatusWings(n8nFailedOn: tapped.tab) == tapped { self.acknowledge() }
        }
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "n8nDemo") {
                startDemo()
                return
            }
            // `WISP_N8N_KEY=… WISP_N8N_URL=… wisp`: a live test with a key that stays in memory.
            let environment = ProcessInfo.processInfo.environment
            if let key = environment["WISP_N8N_KEY"], !key.isEmpty {
                poller.start()
                if let address = environment["WISP_N8N_URL"].flatMap(N8nServer.normalized) { server = address }
                client = N8nClient(server: server, key: key, transport: transport)
                status = .connected
                prefs.unavailableTabs.remove(.n8n)
                poller.setHasKey(true)
                settingsChanged()
                return
            }
        #endif
        start()
    }

    private func placeTabOnce() {
        guard !UserDefaults.standard.bool(forKey: Key.tabPlaced) else { return }
        UserDefaults.standard.set(true, forKey: Key.tabPlaced)
        let prefs = Preferences.shared
        prefs.placeTab(.n8n, after: .vercel)
        prefs.setTab(.n8n, shown: false)
    }

    #if DEBUG
        /// `-n8nDemo YES`: board 21's two workflows, without a key.
        func startDemo() {
            let now = Date()
            status = .connected
            isReachable = true
            lastSync = now
            workflows = [
                N8nWorkflow(id: "w1", name: "My workflow", isActive: false),
                N8nWorkflow(id: "w2", name: "My workflow 2", isActive: false),
            ]
            executions = [
                N8nExecution(id: "2", workflowID: "w2", status: .failed, mode: "manual", started: now.addingTimeInterval(-60)),
                N8nExecution(id: "1", workflowID: "w1", status: .success, mode: "manual", started: now.addingTimeInterval(-90)),
            ]
            failures = ["2": N8nFailure(node: "Fout", message: "test fout")]
            newFailures = [executions[0]]
            Preferences.shared.unavailableTabs.remove(.n8n)
            publishAlerts()
        }
    #endif
}

extension StatusWings {
    /// n8n on the closed notch (board 22): red *n8n* and *Failed*, until you look.
    init(n8nFailedOn tab: WispTab) {
        self.init(
            icon: .none, left: "n8n", leftColor: Theme.redText, right: String(localized: "Failed"),
            rightColor: Theme.textPrimary, tab: tab)
    }
}
