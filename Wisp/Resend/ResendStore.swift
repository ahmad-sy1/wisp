import AppKit
import Combine

/// The emails Resend sent in the last 24 hours, read with an API key from the Keychain.
/// Asked every minute while the tab or the Home tile shows, every 5 minutes in the background
/// only while bounces may reach the closed notch, and never while the Mac sleeps or is locked.
@MainActor
final class ResendStore: ObservableObject {
    static let shared = ResendStore()

    @Published private(set) var status: KeyedServiceStatus = .notConnected
    /// `nil` until Resend answered once.
    @Published private(set) var emails: [ResendEmail]?
    @Published private(set) var lastSync: Date?
    /// Bounces since you last looked.
    @Published private(set) var newBounces: [ResendEmail] = []
    /// All or only bounced, in the tab.
    @Published var filter: ResendFilter = .all

    /// A bounce on the closed notch until you've looked (on by default).
    @Published var notifyBounces: Bool {
        didSet {
            UserDefaults.standard.set(notifyBounces, forKey: Key.notifyBounces)
            settingsChanged()
        }
    }

    /// What the closed notch shows: how many bounced since you looked.
    @Published private(set) var bounceAlert: Int?

    var hasKey: Bool { status.hasKey }

    func summary(now: Date = Date()) -> ResendSummary { ResendSummary(emails: emails ?? [], now: now) }

    private let transport = URLSessionTransport()
    private var client: ResendClient?
    private var watch = ResendWatch()
    private lazy var poller = KeyedPoller { [weak self] in await self?.sync() }
    private var subscriptions: Set<AnyCancellable> = []

    private enum Key {
        static let key = "resend-key"
        static let seen = "resendSeenBounces"
        static let rejectedSince = "resendRejectedSince"
        static let notifyBounces = "resendNotifyBounces"
        static let tabPlaced = "resendTabPlaced"
    }

    private init() {
        notifyBounces = UserDefaults.standard.object(forKey: Key.notifyBounces) as? Bool ?? true
    }

    func start() {
        poller.start()
        guard let key = Keychain.get(Key.key) else { return }
        client = ResendClient(key: key, transport: transport)
        watch.seen = UserDefaults.standard.stringArray(forKey: Key.seen).map(Set.init)
        if let since = UserDefaults.standard.object(forKey: Key.rejectedSince) as? Date {
            status = .rejected(since: since)
            return
        }
        // Accepted before: connected until Resend says otherwise (nothing may ask with the notch closed).
        status = .connected
        poller.setHasKey(true)
        settingsChanged()
    }

    // MARK: - Key

    /// *Test* in Settings: checks what was typed (or the stored key) and stores a new key that works.
    func test(_ typed: String) async -> KeyTestResult {
        let key = typed.isEmpty ? (Keychain.get(Key.key) ?? "") : typed
        let candidate = ResendClient(key: key, transport: transport)
        do {
            try await candidate.check()
        } catch KeyedServiceError.rejected {
            return .failed(
                String(localized: "Resend refused this key. A key with sending access only can't read emails: use full access."))
        } catch {
            return .failed(String(localized: "Couldn't reach Resend. Check your connection and try again."))
        }
        if !typed.isEmpty || status != .connected { store(key) }
        return .works(String(localized: "The key works"))
    }

    private func store(_ key: String) {
        let first = !hasKey
        Keychain.set(key, for: Key.key)
        UserDefaults.standard.removeObject(forKey: Key.rejectedSince)
        client = ResendClient(key: key, transport: transport)
        if first {
            emails = nil
            watch = ResendWatch()
            UserDefaults.standard.removeObject(forKey: Key.seen)
            placeTabOnce()
        }
        // *Test* just proved the key works.
        status = .connected
        poller.setHasKey(true)
        poller.askNow()
        settingsChanged()
    }

    func disconnect() {
        client = nil
        Keychain.remove(Key.key)
        for key in [Key.seen, Key.rejectedSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        emails = nil
        newBounces = []
        watch = ResendWatch()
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
            let list = try await client.emails(since: Date().addingTimeInterval(-ResendSummary.window))
            guard self.client?.key == client.key else { return }
            status = .connected
            lastSync = Date()
            apply(list)
        } catch KeyedServiceError.rejected {
            guard self.client?.key == client.key else { return }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.rejectedSince)
            status = .rejected(since: since)
            poller.setHasKey(false)
            publishAlerts()
        } catch {
            // Offline or Resend is down: keep what shows and try again later.
        }
    }

    private func apply(_ list: [ResendEmail]) {
        emails = list
        var watch = self.watch
        newBounces = watch.newBounces(in: list)
        self.watch = watch
        saveSeen()
        publishAlerts()
    }

    /// You looked (the tab, the Home tile, Settings → Resend, or a click on the status while
    /// the tab is off): the bounces aren't news any more.
    func acknowledge() {
        guard let emails, !newBounces.isEmpty else { return }
        watch.acknowledge(emails)
        saveSeen()
        newBounces = []
        publishAlerts()
    }

    private func saveSeen() {
        UserDefaults.standard.set(watch.seen.map { Array($0) }, forKey: Key.seen)
    }

    private func settingsChanged() {
        poller.setWantsBackground(hasKey && notifyBounces)
        publishAlerts()
    }

    private func publishAlerts() {
        bounceAlert = status == .connected && notifyBounces && !newBounces.isEmpty ? newBounces.count : nil
    }

    // MARK: - The rest of wisp

    /// The tab exists once Resend is added or has a key, switched off the first time; the
    /// bounce status goes to the closed notch.
    func attach(to notch: NotchController) {
        let prefs = Preferences.shared
        $status.map(\.hasKey)
            .combineLatest(prefs.$addedIntegrations.map { $0.contains(.resend) })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available { prefs.unavailableTabs.remove(.resend) } else { prefs.unavailableTabs.insert(.resend) }
            }
            .store(in: &subscriptions)
        $bounceAlert
            .removeDuplicates()
            .combineLatest(prefs.$hiddenTabs.map { !$0.contains(.resend) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { count, tabOn in
                notch.report(.emailBounced, count.map { .status(StatusWings(bounces: $0, tab: tabOn ? .resend : .home)) })
            }
            .store(in: &subscriptions)
        // With the tab off, a click on the bounce status opens Home: that click is looking.
        notch.onStatusTap { [weak self] tapped in
            guard let self, tapped.tab != .resend, let count = self.bounceAlert else { return }
            if StatusWings(bounces: count, tab: tapped.tab) == tapped { self.acknowledge() }
        }
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "resendDemo") {
                startDemo()
                return
            }
            // `WISP_RESEND_KEY=… wisp`: a live test with a key that stays in memory, never in the Keychain.
            if let key = ProcessInfo.processInfo.environment["WISP_RESEND_KEY"], !key.isEmpty {
                poller.start()
                client = ResendClient(key: key, transport: transport)
                status = .connecting
                prefs.unavailableTabs.remove(.resend)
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
        prefs.placeTab(.resend, after: .vercel)
        prefs.setTab(.resend, shown: false)
    }

    #if DEBUG
        /// `-resendDemo YES`: board 18's two test emails, without a key.
        func startDemo() {
            let now = Date()
            status = .connected
            lastSync = now
            let list = [
                ResendEmail(
                    id: "e2", to: ["bounced@resend.dev"], subject: "wisp test", created: now.addingTimeInterval(-60),
                    outcome: .bounced),
                ResendEmail(
                    id: "e1", to: ["delivered@resend.dev"], subject: "wisp test", created: now.addingTimeInterval(-120),
                    outcome: .delivered),
            ]
            emails = list
            newBounces = [list[0]]
            Preferences.shared.unavailableTabs.remove(.resend)
            publishAlerts()
        }
    #endif
}

extension StatusWings {
    /// Resend on the closed notch (board 22): orange *Bounce* and how many, until you look.
    init(bounces: Int, tab: WispTab) {
        self.init(
            icon: .none, left: String(localized: "Bounce"), leftColor: Theme.warning, right: "\(bounces)",
            rightColor: Theme.textPrimary, tab: tab)
    }
}
