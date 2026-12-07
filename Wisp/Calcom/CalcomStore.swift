import AppKit
import Combine

/// Your next Cal.com bookings, read with an API key from the Keychain. Asked every minute while
/// the tab or the Home tile shows, every 5 minutes in the background only while the closed-notch
/// countdown is on, and never while the Mac sleeps or is locked. The countdown itself needs no
/// asking: one wake-up when a booking comes within ten minutes, then one a minute while it shows.
@MainActor
final class CalcomStore: ObservableObject {
    static let shared = CalcomStore()

    @Published private(set) var status: KeyedServiceStatus = .notConnected
    @Published private(set) var name: String?
    /// `nil` until Cal.com answered once.
    @Published private(set) var bookings: [CalcomBooking]?
    @Published private(set) var lastSync: Date?
    /// The booking on the closed notch, with its countdown.
    @Published private(set) var soon: (booking: CalcomBooking, countdown: String)?

    /// The countdown on the closed notch ten minutes before a booking (on by default).
    @Published var notifySoon: Bool {
        didSet {
            UserDefaults.standard.set(notifySoon, forKey: Key.notifySoon)
            settingsChanged()
        }
    }

    var hasKey: Bool { status.hasKey }

    func upcoming(now: Date = Date()) -> [CalcomBooking] { CalcomSchedule.upcoming(bookings ?? [], now: now) }

    private let transport = URLSessionTransport()
    private var client: CalcomClient?
    private lazy var poller = KeyedPoller { [weak self] in await self?.sync() }
    private var countdownWork: DispatchWorkItem?
    private var subscriptions: Set<AnyCancellable> = []

    private enum Key {
        static let key = "calcom-key"
        static let name = "calcomName"
        static let rejectedSince = "calcomRejectedSince"
        static let notifySoon = "calcomNotifySoon"
        static let tabPlaced = "calcomTabPlaced"
    }

    private init() {
        notifySoon = UserDefaults.standard.object(forKey: Key.notifySoon) as? Bool ?? true
    }

    func start() {
        poller.start()
        guard let key = Keychain.get(Key.key) else { return }
        client = CalcomClient(key: key, transport: transport)
        name = UserDefaults.standard.string(forKey: Key.name)
        if let since = UserDefaults.standard.object(forKey: Key.rejectedSince) as? Date {
            status = .rejected(since: since)
            return
        }
        // Accepted before: connected until Cal.com says otherwise (nothing may ask with the notch closed).
        status = .connected
        poller.setHasKey(true)
        settingsChanged()
    }

    // MARK: - Key

    /// *Test* in Settings: checks what was typed (or the stored key) and stores a new key that works.
    func test(_ typed: String) async -> KeyTestResult {
        let key = typed.isEmpty ? (Keychain.get(Key.key) ?? "") : typed
        let candidate = CalcomClient(key: key, transport: transport)
        let who: String
        do {
            who = try await candidate.name()
        } catch KeyedServiceError.rejected {
            return .failed(String(localized: "Cal.com refused this key. Check that it hasn't expired."))
        } catch {
            return .failed(String(localized: "Couldn't reach Cal.com. Check your connection and try again."))
        }
        if !typed.isEmpty || status != .connected { store(key, name: who) }
        return .works(who.isEmpty ? String(localized: "The key works") : String(localized: "The key works · \(who)"))
    }

    private func store(_ key: String, name who: String) {
        let first = !hasKey
        Keychain.set(key, for: Key.key)
        UserDefaults.standard.removeObject(forKey: Key.rejectedSince)
        UserDefaults.standard.set(who, forKey: Key.name)
        client = CalcomClient(key: key, transport: transport)
        name = who
        if first {
            bookings = nil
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
        for key in [Key.name, Key.rejectedSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        name = nil
        bookings = nil
        lastSync = nil
        poller.setHasKey(false)
        updateCountdown()
    }

    // MARK: - Asking

    func setVisible(_ visible: Bool, by watcher: String) { poller.setVisible(visible, by: watcher) }

    func refresh() { poller.askNow() }

    private func sync() async {
        guard let client else { return }
        do {
            let list = try await client.upcoming()
            guard self.client?.key == client.key else { return }
            status = .connected
            lastSync = Date()
            bookings = list
            updateCountdown()
        } catch KeyedServiceError.rejected {
            guard self.client?.key == client.key else { return }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.rejectedSince)
            status = .rejected(since: since)
            poller.setHasKey(false)
            updateCountdown()
        } catch {
            // Offline or Cal.com is down: keep what shows and try again later.
        }
    }

    private func settingsChanged() {
        poller.setWantsBackground(hasKey && notifySoon)
        updateCountdown()
    }

    /// Recomputes the closed-notch countdown and sets one wake-up for its next change.
    private func updateCountdown() {
        countdownWork?.cancel()
        countdownWork = nil
        let now = Date()
        let list = status == .connected && notifySoon ? (bookings ?? []) : []
        let next = CalcomSchedule.soon(list, now: now)
        let shown = next.map { ($0, CalcomSchedule.countdown(to: $0.start, now: now)) }
        if shown?.0 != soon?.booking || shown?.1 != soon?.countdown { soon = shown }
        guard let change = CalcomSchedule.nextChange(list, now: now) else { return }
        let work = DispatchWorkItem { [weak self] in self?.updateCountdown() }
        countdownWork = work
        // By the wall clock, so a Mac that slept still wakes it on time.
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + max(change.timeIntervalSince(now), 1), execute: work)
    }

    func join(_ booking: CalcomBooking) {
        if let url = booking.videoURL { NSWorkspace.shared.open(url) }
    }

    // MARK: - The rest of wisp

    /// The tab exists once Cal.com is added or has a key, switched off the first time; the
    /// countdown goes to the closed notch.
    func attach(to notch: NotchController) {
        let prefs = Preferences.shared
        $status.map(\.hasKey)
            .combineLatest(prefs.$addedIntegrations.map { $0.contains(.calcom) })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available { prefs.unavailableTabs.remove(.calcom) } else { prefs.unavailableTabs.insert(.calcom) }
            }
            .store(in: &subscriptions)
        $soon
            .map { $0.map { (countdown: $0.countdown, joinable: $0.booking.videoURL != nil) } }
            .removeDuplicates { $0?.countdown == $1?.countdown && $0?.joinable == $1?.joinable }
            .combineLatest(prefs.$hiddenTabs.map { !$0.contains(.calcom) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { soon, tabOn in
                notch.report(
                    .bookingSoon,
                    soon.map {
                        .status(StatusWings(countdown: $0.countdown, joinable: $0.joinable, tab: tabOn ? .calcom : .home))
                    })
            }
            .store(in: &subscriptions)
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "calcomDemo") {
                startDemo()
                return
            }
            // `WISP_CALCOM_KEY=… wisp`: a live test with a key that stays in memory, never in the Keychain.
            if let key = ProcessInfo.processInfo.environment["WISP_CALCOM_KEY"], !key.isEmpty {
                poller.start()
                client = CalcomClient(key: key, transport: transport)
                status = .connected
                prefs.unavailableTabs.remove(.calcom)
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
        prefs.placeTab(.calcom, after: .vercel)
        prefs.setTab(.calcom, shown: false)
    }

    #if DEBUG
        /// `-calcomDemo YES`: a booking in eight minutes and two later ones, without a key.
        func startDemo() {
            let now = Date()
            func booking(_ id: String, _ title: String, in minutes: Double, length: Double) -> CalcomBooking {
                let start = now.addingTimeInterval(minutes * 60)
                return CalcomBooking(
                    id: id, title: title, start: start, end: start.addingTimeInterval(length * 60), with: "Ahmad Alasmi",
                    videoURL: URL(string: "https://app.cal.com/video/demo"), place: "Cal Video")
            }
            status = .connected
            name = "Ahmad Alasmi"
            lastSync = now
            bookings = [
                booking("b1", "15 Minuten afspraak", in: 8, length: 15),
                booking("b2", "30 Minuten afspraak", in: 14 * 24 * 60, length: 30),
                booking("b3", "15 Minuten afspraak", in: 29 * 24 * 60, length: 15),
            ]
            Preferences.shared.unavailableTabs.remove(.calcom)
            updateCountdown()
        }
    #endif
}

extension StatusWings {
    /// Cal.com on the closed notch (board 22): *10 min* on the left and a blue *Join* when the
    /// booking has a video link. A click opens the tab, which has the Join key.
    init(countdown: String, joinable: Bool, tab: WispTab) {
        self.init(
            icon: .none, left: countdown, leftColor: Theme.textPrimary, right: joinable ? String(localized: "Join") : "",
            rightColor: Theme.info, tab: tab)
    }
}
