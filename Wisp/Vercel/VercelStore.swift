import AppKit
import Combine

/// Vercel's deployments, asked for every minute while connected and every 5 s while one builds.
/// The token lives in the Keychain. Sleep and a locked screen stop the questions; waking asks
/// at once.
@MainActor
final class VercelStore: ObservableObject {
    static let shared = VercelStore()

    enum Status: Equatable {
        case notConnected
        case connecting
        case connected
        /// Vercel stopped accepting the token.
        case signedOut(since: Date)
    }

    @Published private(set) var status: Status = .notConnected
    @Published private(set) var username: String?
    /// `nil` until Vercel answered once.
    @Published private(set) var deployments: [VercelDeployment]?
    @Published private(set) var watch = VercelWatch()
    @Published private(set) var alerts: [VercelCompact] = []
    @Published private(set) var lastSync: Date?
    /// Redeploys under way, by the deployment they repeat.
    @Published private(set) var redeploying: Set<String> = []
    @Published private(set) var actionError: String?
    /// The deployment `actionError` is about.
    @Published private(set) var actionErrorID: String?

    /// The deployment the tab shows in detail.
    @Published var detailID: String?
    @Published private(set) var detailLog: [String] = []

    /// A failed deploy that may peek.
    var onFailed: (VercelDeployment, String?) -> Void = { _, _ in }

    var hasConnection: Bool { status != .notConnected }
    /// The latest deploy of each project.
    var rows: [VercelDeployment] { watch.latest }

    var tokenSuffix: String { String((Keychain.get(Key.token) ?? "").suffix(4)) }

    private let transport = URLSessionTransport()
    private var client: VercelClient?
    private var pending: DispatchWorkItem?
    private var liveWork: DispatchWorkItem?
    private var detailTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var asleep = false
    private var isSyncing = false
    /// Asked for while a round ran (a new token): another round follows at once.
    private var syncAgain = false

    private enum Key {
        static let token = "vercel-token"
        static let username = "vercelUsername"
        static let seen = "vercelSeenFailures"
        static let signedOutSince = "vercelSignedOutSince"
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        let pause: (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                self?.asleep = true
                self?.pending?.cancel()
            }
        }
        let resume: (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.asleep else { return }
                self.asleep = false
                self.schedule(after: 3)
            }
        }
        observers = [
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main, using: pause),
            center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: pause),
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: resume),
            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: resume),
        ]
        username = UserDefaults.standard.string(forKey: Key.username)
        guard let token = Keychain.get(Key.token) else { return }
        client = VercelClient(token: token, transport: transport)
        watch = VercelWatch(seenFailures: Set(UserDefaults.standard.stringArray(forKey: Key.seen) ?? []))
        if let since = UserDefaults.standard.object(forKey: Key.signedOutSince) as? Date {
            status = .signedOut(since: since)
            return
        }
        status = .connecting
        schedule(after: 0)
    }

    // MARK: - Token

    /// Checks a token and stores it only when Vercel accepts it.
    func connect(token: String) async -> CredentialCheck {
        let candidate = VercelClient(token: token, transport: transport)
        do {
            let name = try await candidate.username()
            if status == .notConnected { Preferences.shared.placeTab(.vercel, after: .github) }
            Keychain.set(token, for: Key.token)
            UserDefaults.standard.removeObject(forKey: Key.signedOutSince)
            UserDefaults.standard.set(name, forKey: Key.username)
            client = candidate
            username = name
            deployments = nil
            watch = VercelWatch(seenFailures: Set(UserDefaults.standard.stringArray(forKey: Key.seen) ?? []))
            status = .connecting
            schedule(after: 0)
            return .accepted
        } catch VercelError.rejected {
            return .rejected
        } catch {
            return .unreachable
        }
    }

    func disconnect() {
        pending?.cancel()
        liveWork?.cancel()
        detailTask?.cancel()
        client = nil
        Keychain.remove(Key.token)
        for key in [Key.username, Key.seen, Key.signedOutSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        username = nil
        deployments = nil
        watch = VercelWatch()
        lastSync = nil
        detailID = nil
        publishAlerts()
    }

    // MARK: - Asking

    func refresh() { schedule(after: 0) }

    private func schedule(after delay: TimeInterval) {
        pending?.cancel()
        guard client != nil, !asleep, status != .notConnected else { return }
        if case .signedOut = status { return }
        let work = DispatchWorkItem { [weak self] in
            Task { await self?.sync() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func sync() async {
        guard let client else { return }
        guard !isSyncing else {
            syncAgain = true
            return
        }
        isSyncing = true
        defer {
            isSyncing = false
            if syncAgain {
                syncAgain = false
                schedule(after: 0)
            }
        }
        do {
            let list = try await client.deployments()
            // Disconnected or another token meanwhile: this answer is stale, the new token's round follows.
            guard self.client?.token == client.token else {
                syncAgain = true
                return
            }
            if username == nil, let name = try? await client.username() {
                username = name
                UserDefaults.standard.set(name, forKey: Key.username)
            }
            apply(list)
            status = .connected
            lastSync = Date()
        } catch VercelError.rejected {
            guard self.client?.token == client.token else {
                syncAgain = true
                return
            }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.signedOutSince)
            status = .signedOut(since: since)
            publishAlerts()
            return
        } catch {
            // Offline or Vercel is down: keep what shows and try again.
        }
        schedule(after: watch.interval)
    }

    private func apply(_ list: [VercelDeployment]) {
        deployments = list
        var watch = self.watch
        let changes = watch.update(with: list, now: Date())
        self.watch = watch
        saveSeen()
        publishAlerts()
        for change in changes {
            switch change {
            case .failed(let deployment): reportFailure(deployment)
            case .live: scheduleLiveEnd()
            }
        }
    }

    private func reportFailure(_ deployment: VercelDeployment) {
        guard let client else { return }
        Task {
            let log = (try? await client.buildLog(deployment)) ?? []
            onFailed(deployment, LogText.reason(in: log))
        }
    }

    /// *live* shows ten seconds, then goes.
    private func scheduleLiveEnd() {
        liveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            var watch = self.watch
            watch.expireLive(now: Date())
            self.watch = watch
            self.publishAlerts()
        }
        liveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + VercelWatch.liveFor + 0.1, execute: work)
    }

    private func publishAlerts() {
        alerts = status == .connected || status == .connecting ? watch.compacts(now: Date()) : []
    }

    private func saveSeen() {
        UserDefaults.standard.set(Array(watch.seenFailures), forKey: Key.seen)
    }

    /// You looked at the tab: a failure stops counting on the closed notch.
    func acknowledge() {
        var watch = self.watch
        watch.acknowledge()
        guard watch != self.watch else { return }
        self.watch = watch
        saveSeen()
        publishAlerts()
    }

    // MARK: - Actions (each only after a click)

    func redeploy(_ deployment: VercelDeployment) {
        guard let client, !redeploying.contains(deployment.id) else { return }
        redeploying.insert(deployment.id)
        actionError = nil
        Task {
            do {
                try await client.redeploy(deployment)
            } catch VercelError.rejected {
                actionError = String(localized: "Vercel didn't allow the redeploy. The token may be read-only.")
                actionErrorID = deployment.id
            } catch {
                actionError = String(localized: "Couldn't reach Vercel.")
                actionErrorID = deployment.id
            }
            redeploying.remove(deployment.id)
            // Back to the list only when it worked; a failure stays in view with its message.
            if actionError == nil, detailID == deployment.id { detailID = nil }
            schedule(after: 1)
        }
    }

    func open(_ deployment: VercelDeployment) {
        if let url = URL(string: "https://\(deployment.url)") { NSWorkspace.shared.open(url) }
    }

    func openInspector(_ deployment: VercelDeployment) {
        NSWorkspace.shared.open(deployment.inspectorURL ?? URL(string: VercelLinks.dashboard)!)
    }

    func openCommit(_ deployment: VercelDeployment) {
        if let url = deployment.commitURL { NSWorkspace.shared.open(url) }
    }

    // MARK: - Detail

    /// While a deployment's detail is on screen: its build log, every 3 s while it builds.
    func watchDetail(_ id: String) {
        detailTask?.cancel()
        detailLog = []
        // A message belongs to the deploy it was about.
        actionError = nil
        guard let client else { return }
        detailTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let deployment = self?.deployments?.first(where: { $0.id == id }) else { return }
                if let log = try? await client.buildLog(deployment), !Task.isCancelled { self?.detailLog = log }
                guard deployment.state.isUnderway else { return }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func stopWatchingDetail() {
        detailTask?.cancel()
        detailTask = nil
    }

    #if DEBUG
        /// `-vercelDemo YES`: a building, a failed and a live project, for trying the tab without a token.
        func startDemo() {
            let now = Date()
            func deployment(
                _ id: String, _ project: String, _ state: VercelDeployment.State, production: Bool, branch: String,
                minutes: Double, message: String, pr: Int? = nil
            ) -> VercelDeployment {
                VercelDeployment(
                    id: id, project: project, url: "\(project).vercel.app", state: state, isProduction: production,
                    created: now.addingTimeInterval(-minutes * 60), buildingAt: now.addingTimeInterval(-minutes * 60),
                    readyAt: state.isUnderway ? nil : now.addingTimeInterval(-minutes * 60 + 68), branch: branch,
                    commitMessage: message, commitURL: nil, pullRequest: pr, inspectorURL: nil, teamID: nil)
            }
            username = "ahmad-sy1"
            status = .connected
            lastSync = now
            apply([
                deployment(
                    "d1", "rihlah", .building, production: false, branch: "feat/trip-split", minutes: 0.7,
                    message: "feat: split costs per person", pr: 52),
                deployment("d2", "website", .error, production: true, branch: "main", minutes: 12, message: "fix: nav on mobile"),
                deployment("d3", "wws-calc", .ready, production: true, branch: "main", minutes: 120, message: "docs: new screenshots"),
            ])
            var watch = self.watch
            watch.seenFailures = []
            self.watch = watch
            publishAlerts()
        }
    #endif
}
