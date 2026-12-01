import AppKit

/// Asks a keyed service (Stripe, Resend, Cal.com, Notion, n8n) when `KeyedPollPlan` says so:
/// every minute while its tab or Home tile shows, every 5 minutes in the background only for a
/// closed-notch status, and never while the Mac sleeps or the screen is off or locked.
@MainActor
final class KeyedPoller {
    private(set) var plan = KeyedPollPlan()
    private(set) var lastAsked: Date?
    private let work: @MainActor () async -> Void
    private var pending: DispatchWorkItem?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var watchers: Set<String> = []
    private var isRunning = false
    private var runAgain = false

    init(work: @escaping @MainActor () async -> Void) {
        self.work = work
    }

    func start() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let pause: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.setAsleep(true) }
        }
        let resume: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.setAsleep(false) }
        }
        observers = [
            (workspace, workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main, using: pause)),
            (
                workspace,
                workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: pause)
            ),
            (workspace, workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: resume)),
            (
                workspace,
                workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: resume)
            ),
            (
                distributed,
                distributed.addObserver(
                    forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main, using: pause)
            ),
            (
                distributed,
                distributed.addObserver(
                    forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main, using: resume)
            ),
        ]
    }

    /// A key was stored or removed.
    func setHasKey(_ hasKey: Bool) {
        plan.hasKey = hasKey
        if !hasKey { lastAsked = nil }
        reschedule(askNow: hasKey)
    }

    /// A closed-notch status was switched on or off.
    func setWantsBackground(_ wants: Bool) {
        guard plan.wantsBackground != wants else { return }
        plan.wantsBackground = wants
        reschedule(askNow: wants)
    }

    /// The tab or the Home tile appeared (`true`) or went (`false`).
    func setVisible(_ visible: Bool, by watcher: String) {
        if visible { watchers.insert(watcher) } else { watchers.remove(watcher) }
        let isVisible = !watchers.isEmpty
        guard plan.isVisible != isVisible else { return }
        plan.isVisible = isVisible
        reschedule(askNow: isVisible)
    }

    /// Ask now, whatever the last answer: a new key, or *Refresh*.
    func askNow() {
        lastAsked = nil
        reschedule(askNow: true)
    }

    private func setAsleep(_ asleep: Bool) {
        guard plan.asleep != asleep else { return }
        plan.asleep = asleep
        // Waking asks at once, after a moment for the network to come back.
        reschedule(askNow: !asleep, delay: 3)
    }

    private func reschedule(askNow: Bool, delay: TimeInterval = 0) {
        pending?.cancel()
        pending = nil
        if askNow, plan.shouldAskNow(lastAsked: lastAsked, now: Date()) {
            schedule(after: delay)
        } else if let interval = plan.interval {
            let since = lastAsked.map { Date().timeIntervalSince($0) } ?? interval
            schedule(after: max(interval - since, 0))
        }
    }

    private func schedule(after delay: TimeInterval) {
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in await self?.run() }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func run() async {
        guard plan.interval != nil else { return }
        guard !isRunning else {
            runAgain = true
            return
        }
        isRunning = true
        lastAsked = Date()
        await work()
        isRunning = false
        if runAgain {
            runAgain = false
            lastAsked = nil
        }
        reschedule(askNow: lastAsked == nil)
    }
}
