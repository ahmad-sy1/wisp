import AppKit

/// What the focus session is about, and where that came from.
struct FocusTask: Equatable {
    enum Source: Equatable {
        /// The calendar event that is on right now.
        case calendar
        /// Guessed from the app in front (and its Claude Code project, if any).
        case automatic(app: String, project: String?)
        /// Typed by the user.
        case manual
    }

    var name: String
    var source: Source
    /// Key under which a correction is remembered ("com.jetbrains.intellij|wisp").
    var learnKey: String?
}

/// "This app (and project) means this task" (Settings → Focus, board 10.6).
struct FocusRule: Identifiable {
    /// "com.jetbrains.intellij|wisp", or only the app.
    let key: String
    let task: String
    /// Added in Settings, rather than learned from a correction.
    let isOwn: Bool

    var id: String { key }

    /// "com.jetbrains.intellij|wisp" → "IntelliJ IDEA · wisp".
    static func describe(_ key: String) -> String {
        let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
        let bundle = parts.first ?? key
        let app =
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            ?? bundle
        return parts.count > 1 ? "\(app) · \(parts[1])" : app
    }
}

/// The focus timer (board 4): 25 / 50 / 90 minutes, the history of sessions, and a guess
/// of what you are working on.
///
/// No timer ticks in here: a running session is an end date plus one scheduled work
/// item for the moment it ends. Views that show the countdown redraw themselves (once a
/// second, only while visible). The history only changes when a session ends.
@MainActor
final class FocusStore: ObservableObject {
    static let shared = FocusStore()

    enum Phase: Equatable {
        case idle
        case running(end: Date)
        case paused(remaining: TimeInterval)
        case finished
    }

    static let durations = [25, 50, 90]

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var task: FocusTask?
    /// Every session of five minutes or more (`Core/FocusHistory`), kept on this Mac only.
    @Published private(set) var history: FocusHistory
    /// The Focus tab shows the Week page instead of the timer. Back to the timer whenever
    /// the tab goes away, so opening it always starts on the timer.
    @Published var showsWeek = false
    /// Learned corrections: app (and project) → task name.
    @Published private(set) var learned: [String: String]
    /// Rules added in Settings: app (and project) → task name.
    @Published private(set) var ownRules: [String: String]

    @Published var minutes: Int {
        didSet { defaults.set(minutes, forKey: Key.minutes) }
    }
    @Published var doNotDisturb: Bool {
        didSet { defaults.set(doNotDisturb, forKey: Key.dnd) }
    }
    @Published var startMusic: Bool {
        didSet { defaults.set(startMusic, forKey: Key.music) }
    }
    /// The daily goal in minutes; 0 is off (the default).
    @Published var dailyGoalMinutes: Int {
        didSet {
            defaults.set(dailyGoalMinutes, forKey: Key.goal)
            // Someone who sets a goal doesn't need it suggested any more.
            if dailyGoalMinutes > 0 { goalOffered = true }
        }
    }
    /// The weekdays a streak counts on (1 is Sunday … 7 is Saturday); Monday to Friday by default.
    @Published var streakWeekdays: Set<Int> {
        didSet { defaults.set(streakWeekdays.sorted(), forKey: Key.streakDays) }
    }
    /// "You average X. Set a goal?" has been answered (or a goal was set); it shows once.
    @Published var goalOffered: Bool {
        didSet { defaults.set(goalOffered, forKey: Key.goalOffered) }
    }

    /// Called when a session runs out (the notch opens on the Focus tab).
    var onFinished: () -> Void = {}

    /// The Shortcuts wisp runs for "Do not disturb" (macOS has no API for Focus modes).
    static let shortcutOn = "wisp Focus On"
    static let shortcutOff = "wisp Focus Off"

    private let defaults = UserDefaults.standard
    private var endWork: DispatchWorkItem?
    /// When the current stretch of running began, for the session's focused time.
    private var runStart: Date?
    /// The session under way, from its first start to its end or reset.
    private var current: Current?
    private let historyFile = FocusHistoryFile.standard
    /// Writes the history off the main thread, one write at a time.
    private let writer = DispatchQueue(label: "com.ahmadalasmi.wisp.focus-history")

    private struct Current {
        let start: Date
        let planned: TimeInterval
        let doNotDisturb: Bool
        var focused: TimeInterval = 0
    }

    private enum Key {
        static let minutes = "focusMinutes"
        static let dnd = "focusDoNotDisturb"
        static let music = "focusStartMusic"
        static let learned = "focusLearnedTasks"
        static let ownRules = "focusOwnRules"
        static let goal = "focusDailyGoal"
        static let streakDays = "focusStreakDays"
        static let goalOffered = "focusGoalOffered"
        /// Today's numbers before the history existed; removed on launch.
        static let retired = ["focusDay", "focusDaySessions", "focusDaySeconds"]
    }

    private init() {
        let saved = defaults.integer(forKey: Key.minutes)
        minutes = Self.durations.contains(saved) ? saved : 25
        doNotDisturb = defaults.bool(forKey: Key.dnd)
        startMusic = defaults.bool(forKey: Key.music)
        learned = defaults.dictionary(forKey: Key.learned) as? [String: String] ?? [:]
        ownRules = defaults.dictionary(forKey: Key.ownRules) as? [String: String] ?? [:]
        dailyGoalMinutes = max(0, defaults.integer(forKey: Key.goal))
        let days = (defaults.array(forKey: Key.streakDays) as? [Int])?.filter { (1...7).contains($0) }
        streakWeekdays = days.map(Set.init) ?? FocusStreakRule.defaultWeekdays
        goalOffered = defaults.bool(forKey: Key.goalOffered)
        history = FocusHistoryFile.load(from: historyFile, calendar: .current)
        for key in Key.retired { defaults.removeObject(forKey: key) }
        // Days are counted in the time zone the Mac is in: on a trip, regroup the sessions
        // when it changes (an event, so nothing runs in between).
        NotificationCenter.default.addObserver(
            forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { FocusStore.shared.timeZoneChanged() }
        }
    }

    private func timeZoneChanged() {
        NSTimeZone.resetSystemTimeZone()
        history = FocusHistory(sessions: history.sessions, calendar: .current)
    }

    // MARK: - Timer

    var isActive: Bool {
        switch phase {
        case .running, .paused: true
        case .idle, .finished: false
        }
    }

    var total: TimeInterval { TimeInterval(minutes * 60) }

    func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .idle: total
        case .finished: 0
        case .running(let end): max(0, end.timeIntervalSince(now))
        case .paused(let remaining): remaining
        }
    }

    /// 1 when a session starts, 0 when it ends.
    func progress(at now: Date) -> Double {
        switch phase {
        case .idle: 1
        case .finished: 0
        case .running, .paused: remaining(at: now) / total
        }
    }

    func start() {
        let now = Date()
        let left: TimeInterval
        switch phase {
        case .running: return
        case .paused(let remaining): left = remaining
        case .idle, .finished:
            left = total
            current = Current(start: now, planned: total, doNotDisturb: doNotDisturb)
            if task?.source != .manual { refreshTask() }
            if doNotDisturb { Self.runShortcut(Self.shortcutOn) }
            if startMusic, let track = NowPlaying.shared.track, !track.isPlaying { NowPlaying.shared.playPause() }
        }
        runStart = now
        phase = .running(end: now.addingTimeInterval(left))
        scheduleEnd(after: left)
    }

    func pause() {
        guard case .running(let end) = phase else { return }
        let now = Date()
        addFocused(until: now)
        endWork?.cancel()
        phase = .paused(remaining: max(0, end.timeIntervalSince(now)))
    }

    func reset() {
        if case .running = phase { addFocused(until: Date()) }
        let wasActive = isActive
        if wasActive { record(finished: false, end: Date()) }
        endWork?.cancel()
        phase = .idle
        if wasActive && doNotDisturb { Self.runShortcut(Self.shortcutOff) }
    }

    private func scheduleEnd(after seconds: TimeInterval) {
        endWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.finish() }
        endWork = work
        // Wall time: `deadline` stands still while the Mac sleeps, the end date doesn't.
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + seconds, execute: work)
    }

    private func finish() {
        guard case .running(let end) = phase else { return }
        addFocused(until: end)
        record(finished: true, end: end)
        phase = .finished
        if doNotDisturb { Self.runShortcut(Self.shortcutOff) }
        if Preferences.shared.soundsEnabled { NSSound(named: "Glass")?.play() }
        onFinished()
    }

    // MARK: - History

    private func addFocused(until now: Date) {
        guard let runStart else { return }
        self.runStart = nil
        current?.focused += max(0, now.timeIntervalSince(runStart))
    }

    /// Keeps the session that just ended or was stopped (if it lasted five minutes).
    private func record(finished: Bool, end: Date) {
        guard let current else { return }
        self.current = nil
        let source: FocusSession.Source
        var app: String?
        var project: String?
        switch task?.source {
        case .calendar: source = .calendar
        case .automatic(let name, let proj):
            source = proj == nil ? .app : .project
            app = name
            project = proj
        case .manual, nil: source = .manual
        }
        let session = FocusSession(
            start: current.start, end: end, plannedSeconds: current.planned, focusedSeconds: current.focused,
            task: task?.name ?? String(localized: "Focus"), source: source, app: app, project: project,
            ruleKey: task?.learnKey, finished: finished, doNotDisturb: current.doNotDisturb)
        guard history.add(session) else { return }
        save()
    }

    private func save() {
        guard let data = try? FocusHistoryFile.data(history) else { return }
        let file = historyFile
        writer.async { try? FocusHistoryFile.write(data, to: file) }
    }

    /// wisp is quitting: a session under way counts as stopped early, and is on disk
    /// before the app is gone.
    func stopForQuit() {
        if case .running = phase { addFocused(until: Date()) }
        if isActive { record(finished: false, end: Date()) }
        writer.sync {}
    }

    /// *Clear history…* in Settings: every session goes, and so does the file. A session
    /// under way is kept when it ends.
    func clearHistory() {
        history.clear()
        let file = historyFile
        writer.async { FocusHistoryFile.remove(at: file) }
    }

    /// *Change task* on a session in Settings → Focus → History. With `always`, the task
    /// also becomes your own rule for the app and project the session came from, the same
    /// rule *+ Add rule* makes.
    func changeTask(of id: FocusSession.ID, to name: String, always: Bool) {
        let task = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty, let session = history.sessions.first(where: { $0.id == id }) else { return }
        history.setTask(task, source: session.source, for: id)
        save()
        if always, let key = session.ruleKey { makeOwnRule(key, task) }
    }

    /// *Delete* on a session: it goes, and so does its time from the day's total.
    func deleteSession(_ id: FocusSession.ID) {
        history.delete(id)
        save()
    }

    /// "You average 1h 15m. Set a goal?": after seven active days, while no goal is set and
    /// the question hasn't been answered.
    func goalSuggestion(_ now: Date = .now) -> TimeInterval? {
        guard dailyGoal == nil, !goalOffered else { return nil }
        return history.suggestedGoal(FocusDay(now, calendar: history.calendar))
    }

    /// Focused time and sessions on the day `now` is in. Worked out when asked, so a new
    /// day starts by itself without anything running at midnight.
    func today(_ now: Date = .now) -> FocusDayTotal {
        history.total(on: FocusDay(now, calendar: history.calendar))
    }

    /// The goal in seconds, or nil when it is off.
    var dailyGoal: TimeInterval? { dailyGoalMinutes > 0 ? TimeInterval(dailyGoalMinutes * 60) : nil }

    var streakRule: FocusStreakRule { FocusStreakRule(goal: dailyGoal, weekdays: streakWeekdays) }

    // MARK: - What am I working on?

    /// Guesses the task: the calendar event that is on now, otherwise the app in front.
    /// A task the user typed stays until the next reset.
    func refreshTask() {
        if task?.source == .manual, isActive { return }
        if let event = AgendaStore.shared.eventNow() {
            task = FocusTask(name: event, source: .calendar)
            return
        }
        guard let app = Self.frontApp() else {
            task = nil
            return
        }
        let name = app.localizedName ?? String(localized: "Work")
        let bundle = app.bundleIdentifier ?? name
        // A Claude Code session in that app tells which project it is.
        let project = ClaudeSessions.shared.sessions.values
            .filter { $0.host.bundleId == app.bundleIdentifier }
            .max { $0.lastEventAt < $1.lastEventAt }?.project
        let key = project.map { "\(bundle)|\($0)" } ?? bundle
        let guess = rule(for: key) ?? rule(for: bundle) ?? Self.defaultTask(for: bundle, name: name)
        task = FocusTask(name: guess, source: .automatic(app: name, project: project), learnKey: key)
    }

    /// The user typed a task. When it corrects a guess from an app, remember it for next time.
    func setTask(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let key = task?.learnKey, task?.name != trimmed {
            // The correction replaces a rule of your own for the same app and project.
            setOwnRule(key, nil)
            learned[key] = trimmed
            defaults.set(learned, forKey: Key.learned)
        }
        task = FocusTask(name: trimmed, source: .manual, learnKey: task?.learnKey)
    }

    func forget(_ key: String) {
        setOwnRule(key, nil)
        learned[key] = nil
        defaults.set(learned, forKey: Key.learned)
    }

    /// All rules, with a rule of your own over a learned one, sorted by key.
    var rules: [FocusRule] {
        let own = ownRules.map { FocusRule(key: $0.key, task: $0.value, isOwn: true) }
        let others = learned.filter { ownRules[$0.key] == nil }.map { FocusRule(key: $0.key, task: $0.value, isOwn: false) }
        return (own + others).sorted { $0.key < $1.key }
    }

    /// Adds a rule from Settings, or replaces the one for the same app and project.
    func addRule(bundle: String, project: String, task: String) {
        let project = project.trimmingCharacters(in: .whitespacesAndNewlines)
        let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty else { return }
        makeOwnRule(project.isEmpty ? bundle : "\(bundle)|\(project)", task)
    }

    /// Your own rule for an app (and project), in place of a learned one.
    private func makeOwnRule(_ key: String, _ task: String) {
        learned[key] = nil
        defaults.set(learned, forKey: Key.learned)
        setOwnRule(key, task)
    }

    private func rule(for key: String) -> String? { ownRules[key] ?? learned[key] }

    private func setOwnRule(_ key: String, _ task: String?) {
        ownRules[key] = task
        defaults.set(ownRules, forKey: Key.ownRules)
    }

    /// The app in front, leaving out wisp itself and macOS's own screens (login window,
    /// screen saver), which say nothing about the work.
    private static func frontApp() -> NSRunningApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication,
            let id = app.bundleIdentifier,
            id != Bundle.main.bundleIdentifier,
            !["com.apple.loginwindow", "com.apple.ScreenSaver.Engine"].contains(id),
            app.activationPolicy == .regular
        else { return nil }
        return app
    }

    private static func defaultTask(for bundle: String, name: String) -> String {
        let id = bundle.lowercased()
        let coding = [
            "com.jetbrains.", "com.microsoft.vscode", "com.apple.dt.xcode", "com.apple.terminal",
            "com.googlecode.iterm2", "dev.warp.", "com.mitchellh.ghostty", "dev.zed.",
        ]
        if coding.contains(where: { id.hasPrefix($0) }) { return String(localized: "Coding") }
        return name
    }

    // MARK: - Do not disturb

    /// Runs one of the user's Shortcuts by name, if it exists. macOS lets apps switch a
    /// Focus mode only through Shortcuts, so "Do not disturb" relies on these two.
    private static func runShortcut(_ name: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        task.arguments = ["run", name]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
    }
}
