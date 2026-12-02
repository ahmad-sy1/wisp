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
        let distributed: NotificationCenter = DistributedNotificationCenter.default()
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ reason: Pause, paused: Bool) {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.set(reason, paused: paused) }
            }
            observers.append((center, observer))
        }
        on(workspace, NSWorkspace.willSleepNotification, .sleep, paused: true)
        on(workspace, NSWorkspace.didWakeNotification, .sleep, paused: false)
        on(workspace, NSWorkspace.screensDidSleepNotification, .screen, paused: true)
        on(workspace, NSWorkspace.screensDidWakeNotification, .screen, paused: false)
        // The screen wakes on the lock screen: that alone doesn't resume, unlocking does.
        on(distributed, Notification.Name("com.apple.screenIsLocked"), .lock, paused: true)
        on(distributed, Notification.Name("com.apple.screenIsUnlocked"), .lock, paused: false)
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

    /// Why nothing may run: each reason ends on its own (waking, the screen, unlocking).
    private enum Pause { case sleep, screen, lock }
    private var pauses: Set<Pause> = []

    private func set(_ reason: Pause, paused: Bool) {
        if paused { pauses.insert(reason) } else { pauses.remove(reason) }
        let asleep = !pauses.isEmpty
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
