import AppKit
import Combine

/// Stripe's charges of the last seven days, read with a restricted key from the Keychain.
/// Asked every minute while the tab or the Home tile shows, every 5 minutes in the background
/// only while a closed-notch status is on, and never while the Mac sleeps or is locked.
@MainActor
final class StripeStore: ObservableObject {
    static let shared = StripeStore()

    @Published private(set) var status: KeyedServiceStatus = .notConnected
    @Published private(set) var isTestMode = false
    /// `nil` until Stripe answered once.
    @Published private(set) var charges: [StripeCharge]?
    @Published private(set) var lastSync: Date?
    /// False when the week had more charges than wisp reads: totals are at least this much.
    @Published private(set) var isComplete = true
    /// New since you last looked at the tab.
    @Published private(set) var news: [StripeCharge] = []
    @Published private(set) var alerts: [StripeCompact] = []
    /// Today or the last seven days, in the tab.
    @Published var range: StripeRange = .today

    /// A failed payment on the closed notch until you've looked (board 23, on by default).
    @Published var notifyFailed: Bool {
        didSet {
            UserDefaults.standard.set(notifyFailed, forKey: Key.notifyFailed)
            settingsChanged()
        }
    }

    /// Money that came in on the closed notch (off by default).
    @Published var notifyPayments: Bool {
        didSet {
            UserDefaults.standard.set(notifyPayments, forKey: Key.notifyPayments)
            settingsChanged()
        }
    }

    var hasKey: Bool { status.hasKey }

    func summary(_ range: StripeRange, now: Date = Date()) -> StripeSummary {
        StripeSummary(charges: charges ?? [], range: range, now: now)
    }

    private let transport = URLSessionTransport()
    private var client: StripeClient?
    private var watch = StripeWatch()
    private lazy var poller = KeyedPoller { [weak self] in await self?.sync() }
    private var subscriptions: Set<AnyCancellable> = []

    private enum Key {
        static let key = "stripe-key"
        static let seen = "stripeSeenCharges"
        static let rejectedSince = "stripeRejectedSince"
        static let notifyFailed = "stripeNotifyFailed"
        static let notifyPayments = "stripeNotifyPayments"
        static let tabPlaced = "stripeTabPlaced"
    }

    private init() {
        notifyFailed = UserDefaults.standard.object(forKey: Key.notifyFailed) as? Bool ?? true
        notifyPayments = UserDefaults.standard.object(forKey: Key.notifyPayments) as? Bool ?? false
    }

    func start() {
        poller.start()
        guard let key = Keychain.get(Key.key) else { return }
        use(key)
        watch.seen = (UserDefaults.standard.stringArray(forKey: Key.seen)).map(Set.init)
        if let since = UserDefaults.standard.object(forKey: Key.rejectedSince) as? Date {
            status = .rejected(since: since)
            return
        }
        // Accepted before: connected until Stripe says otherwise (nothing may ask with the notch closed).
        status = .connected
        poller.setHasKey(true)
        settingsChanged()
    }

    // MARK: - Key

    /// *Test* in Settings: checks what was typed (or the stored key) and stores a new key that works.
    func test(_ typed: String) async -> KeyTestResult {
        let key = typed.isEmpty ? (Keychain.get(Key.key) ?? "") : typed
        let kind = StripeKeyKind(key)
        if kind == .secret {
            return .failed(
                String(localized: "That's a secret key, which can change things. Create a restricted key with Read permissions only."))
        }
        let candidate = StripeClient(key: key, transport: transport)
        do {
            try await candidate.check()
        } catch KeyedServiceError.rejected {
            return .failed(String(localized: "Stripe refused this key, or it may not read Charges."))
        } catch {
            return .failed(String(localized: "Couldn't reach Stripe. Check your connection and try again."))
        }
        if !typed.isEmpty || status != .connected { store(key) }
        return .works(
            kind.isTestMode ? String(localized: "The key works · test mode") : String(localized: "The key works · live mode"))
    }

    private func store(_ key: String) {
        let first = !hasKey
        Keychain.set(key, for: Key.key)
        UserDefaults.standard.removeObject(forKey: Key.rejectedSince)
        use(key)
        if first {
            charges = nil
            watch = StripeWatch()
            UserDefaults.standard.removeObject(forKey: Key.seen)
            placeTabOnce()
        }
        // *Test* just proved the key works.
        status = .connected
        poller.setHasKey(true)
        poller.askNow()
        settingsChanged()
    }

    private func use(_ key: String) {
        client = StripeClient(key: key, transport: transport)
        isTestMode = StripeKeyKind(key).isTestMode
    }

    func disconnect() {
        client = nil
        Keychain.remove(Key.key)
        for key in [Key.seen, Key.rejectedSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        charges = nil
        news = []
        watch = StripeWatch()
        lastSync = nil
        poller.setHasKey(false)
        publishAlerts()
    }

    // MARK: - Asking

    func setVisible(_ visible: Bool, by watcher: String) { poller.setVisible(visible, by: watcher) }

    func refresh() { poller.askNow() }

    private func sync() async {
        guard let client else { return }
        let start = StripeRange.week.start(now: Date())
        do {
            let list = try await client.charges(since: start)
            // Removed or replaced meanwhile: this answer belongs to the old key.
            guard self.client?.key == client.key else { return }
            // Connected first: the closed notch only hears from a connected store.
            status = .connected
            lastSync = Date()
            isComplete = list.isComplete
            apply(list.charges)
        } catch KeyedServiceError.rejected {
            guard self.client?.key == client.key else { return }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.rejectedSince)
            status = .rejected(since: since)
            poller.setHasKey(false)
            publishAlerts()
        } catch {
            // Offline or Stripe is down: keep what shows and try again later.
        }
    }

    private func apply(_ list: [StripeCharge]) {
        charges = list
        var watch = self.watch
        news = watch.news(in: list)
        self.watch = watch
        saveSeen()
        publishAlerts()
    }

    /// You looked (the tab, the Home tile, Settings → Stripe, or the panel while the tab is
    /// off): what was new isn't any more.
    func acknowledge() {
        guard let charges, !news.isEmpty else { return }
        watch.acknowledge(charges)
        saveSeen()
        news = []
        publishAlerts()
    }

    private func saveSeen() {
        UserDefaults.standard.set(watch.seen.map { Array($0) }, forKey: Key.seen)
    }

    private func settingsChanged() {
        poller.setWantsBackground(hasKey && (notifyFailed || notifyPayments))
        publishAlerts()
    }

    private func publishAlerts() {
        alerts =
            status == .connected
            ? StripeWatch.compacts(news: news, failures: notifyFailed, payments: notifyPayments) : []
    }

    func openDashboard() {
        NSWorkspace.shared.open(StripeLinks.payments(testMode: isTestMode))
    }

    // MARK: - The rest of wisp

    /// The tab exists once Stripe has a key, switched off the first time (Settings → Notch
    /// switches it on); statuses go to the closed notch.
    func attach(to notch: NotchController) {
        let prefs = Preferences.shared
        $status.map(\.hasKey)
            .combineLatest(prefs.$addedIntegrations.map { $0.contains(.stripe) })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available { prefs.unavailableTabs.remove(.stripe) } else { prefs.unavailableTabs.insert(.stripe) }
            }
            .store(in: &subscriptions)
        var reported: Set<ClosedNotchSlot> = []
        $alerts
            .removeDuplicates()
            .combineLatest(prefs.$hiddenTabs.map { !$0.contains(.stripe) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { alerts, tabOn in
                // The switches in Settings decide, not the tab: a click opens Home when the tab is off.
                let bySlot = Dictionary(alerts.map { ($0.slot, $0) }, uniquingKeysWith: { first, _ in first })
                for slot in reported.union(bySlot.keys) {
                    notch.report(slot, bySlot[slot].map { .status(StatusWings($0, tab: tabOn ? .stripe : .home)) })
                }
                reported = Set(bySlot.keys)
            }
            .store(in: &subscriptions)
        // With the tab off, a click on a Stripe status opens Home: that click is looking.
        notch.onStatusTap { [weak self] tapped in
            guard let self, tapped.tab != .stripe else { return }
            if self.alerts.contains(where: { StatusWings($0, tab: tapped.tab) == tapped }) { self.acknowledge() }
        }
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "stripeDemo") {
                startDemo()
                return
            }
            // `WISP_STRIPE_KEY=… wisp`: a live test with a key that stays in memory, never in the Keychain.
            if let key = ProcessInfo.processInfo.environment["WISP_STRIPE_KEY"], !key.isEmpty {
                poller.start()
                use(key)
                status = .connecting
                prefs.unavailableTabs.remove(.stripe)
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
        prefs.placeTab(.stripe, after: .vercel)
        prefs.setTab(.stripe, shown: false)
    }

    #if DEBUG
        /// `-stripeDemo YES`: board 17's day in test mode, without a key.
        func startDemo() {
            let now = Date()
            func charge(_ id: String, _ status: StripeCharge.Status, minutes: Double, last4: String, code: String? = nil)
                -> StripeCharge
            {
                StripeCharge(
                    id: id, amount: 2000, amountRefunded: 0, currency: "usd", status: status,
                    created: now.addingTimeInterval(-minutes * 60), brand: "visa", last4: last4, failureCode: code, isLive: false)
            }
            isTestMode = true
            status = .connected
            lastSync = now
            let list = [
                charge("ch_3", .failed, minutes: 1, last4: "0002", code: "card_declined"),
                charge("ch_2", .succeeded, minutes: 1.2, last4: "4242"),
                charge("ch_1", .succeeded, minutes: 2, last4: "4242"),
            ]
            charges = list
            news = list
            Preferences.shared.unavailableTabs.remove(.stripe)
            publishAlerts()
        }
    #endif
}

extension StatusWings {
    /// Stripe on the closed notch (board 22): red *Stripe* and the amount for a failed
    /// payment, green with what came in for a new one.
    init(_ compact: StripeCompact, tab: WispTab) {
        switch compact {
        case .failed(let amount, let currency):
            self.init(
                icon: .none, left: "Stripe", leftColor: Theme.redText, right: StripeMoney.format(amount, currency: currency),
                rightColor: Theme.textPrimary, tab: tab)
        case .received(let amount, let currency):
            self.init(
                icon: .none, left: "Stripe", leftColor: Theme.ok, right: StripeMoney.short(amount, currency: currency),
                rightColor: Theme.textPrimary, tab: tab)
        }
    }
}

extension StripeCompact {
    var slot: ClosedNotchSlot {
        switch self {
        case .failed: .paymentFailed
        case .received: .paymentReceived
        }
    }
}
