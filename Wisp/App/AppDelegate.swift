import AppKit
import Combine
import SwiftUI

@main
@MainActor
enum WispMain {
    // NSApplication keeps only a weak reference to its delegate.
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notch: NotchController?
    private var hookServer: HookServer?
    private var subscriptions: Set<AnyCancellable> = []
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let notch = NotchController()
        notch.openSettings = { [weak self] in self?.openSettings() }
        self.notch = notch
        setUpStatusItem()
        setUpEditMenu()
        startClaudeHooks(notch: notch)
        startMail(notch: notch)
        startMusic(notch: notch)
        startFocus(notch: notch)
        startGitHub(notch: notch)
        startWhoop(notch: notch)
        startDocker(notch: notch)
        startVercel(notch: notch)
        StripeStore.shared.attach(to: notch)
        ResendStore.shared.attach(to: notch)
        CalcomStore.shared.attach(to: notch)
        ClipboardStore.shared.start()
        startHotKey(notch: notch)
        #if DEBUG
            // `open wisp.app --args -openOnLaunch mail` opens the panel on that tab (for screenshots).
            if let name = UserDefaults.standard.string(forKey: "openOnLaunch") {
                notch.expand(to: WispTab(rawValue: name) ?? .home)
                // `-focusWeek YES` shows the Focus tab's Week page.
                if UserDefaults.standard.bool(forKey: "focusWeek") { FocusStore.shared.showsWeek = true }
                // `-openMore YES` opens the *More* menu of a full tab bar, once the panel is open.
                if UserDefaults.standard.bool(forKey: "openMore") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { notch.model.moreOpen = true }
                }
            }
            // `--args -openOnLaunch agenda -snapshot /tmp/agenda.png` draws the open panel to
            // a PNG once it has settled (data loaded, animations done) and quits.
            // `-settingsPage notch` opens Settings on that page; with `-snapshot` it draws
            // that window instead of the panel.
            let settingsPage = UserDefaults.standard.string(forKey: "settingsPage").flatMap(SettingsPageID.init(rawValue:))
            if let settingsPage {
                SettingsNavigation.shared.page = settingsPage
                // `-focusSection setup` shows Settings → Focus → Setup instead of History.
                if UserDefaults.standard.string(forKey: "focusSection") == "setup" {
                    SettingsNavigation.shared.focusSection = .setup
                }
                // `-addIntegration YES` opens that window on top (Integrations only).
                SettingsNavigation.shared.addingIntegration = UserDefaults.standard.bool(forKey: "addIntegration")
                // `-manageIntegration gmail` opens the Manage window, with `-manageState` for a state.
                SettingsNavigation.shared.managingIntegration = UserDefaults.standard.string(forKey: "manageIntegration")
                    .flatMap(IntegrationID.init(rawValue:))
                openSettings()
            }
            // `-hoverDemo YES`: the closed notch as with the mouse on it (page dots), for snapshots.
            if UserDefaults.standard.bool(forKey: "hoverDemo") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { notch.model.hovering = true }
            }
            if UserDefaults.standard.object(forKey: "swipeDemo") != nil {
                let points = CGFloat(UserDefaults.standard.double(forKey: "swipeDemo"))
                let lift = UserDefaults.standard.bool(forKey: "swipeDemoEnd")
                // After the demo data has arrived.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { notch.demoSwipe(points, lift: lift) }
            }
            if let path = UserDefaults.standard.string(forKey: "snapshot") {
                // `-snapshotDelay 8` for data that takes longer to arrive.
                // From the command line the value is text, so `double(forKey:)` and not `as? Double`.
                let delay =
                    UserDefaults.standard.object(forKey: "snapshotDelay") != nil
                    ? UserDefaults.standard.double(forKey: "snapshotDelay") : 3
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    let url = URL(fileURLWithPath: path)
                    if settingsPage != nil { self.snapshotSettings(to: url) } else { notch.snapshot(to: url) }
                    NSApp.terminate(nil)
                }
            }
        #endif
    }

    /// A focus session under way is kept as stopped early.
    func applicationWillTerminate(_ notification: Notification) {
        FocusStore.shared.stopForQuit()
    }

    /// Opening wisp again (Spotlight, Finder, Dock) shows Settings: on a full menu bar
    /// macOS hides the status item behind the notch, so this is the fallback way in.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    // MARK: - Shortcut

    private func startHotKey(notch: NotchController) {
        let hotKey = HotKeyCenter.shared
        hotKey.onPress = { notch.toggleFromKeyboard() }
        Preferences.shared.$hotKey
            .removeDuplicates()
            .sink { hotKey.set($0) }
            .store(in: &subscriptions)
    }

    // MARK: - Claude Code

    private func startClaudeHooks(notch: NotchController) {
        let sessions = ClaudeSessions.shared
        sessions.onNeedsAttention = { notch.expand(to: .home, byItself: true) }
        sessions.onAnswered = { notch.collapseSoon() }
        notch.canCollapse = { sessions.approval == nil }
        // Browsing the closed notch stays still under a permission request and while focusing
        // with "Do not disturb", like everything else on it.
        notch.isQuiet = {
            let focus = FocusStore.shared
            return sessions.approval != nil || (focus.isActive && focus.doNotDisturb)
        }

        let server = HookServer { event, reply in sessions.handle(event, reply: reply) }
        server.start()
        hookServer = server
    }

    // MARK: - Mail

    private func startMail(notch: NotchController) {
        let mail = MailStore.shared
        mail.$unreadCount
            .removeDuplicates()
            .sink { count in
                notch.model.badges[.mail] = count
                notch.model.unreadCount = count
            }
            .store(in: &subscriptions)
        // The unread count on the closed notch, if wanted.
        mail.$unreadCount
            .combineLatest(mail.$showUnreadOnNotch)
            .map { count, show in show && count > 0 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { on in notch.report(.mail, on ? .mail : nil) }
            .store(in: &subscriptions)
        mail.onNewMail = { message in
            let focus = FocusStore.shared
            // Quiet while focusing with "Do not disturb", and never over a permission request.
            guard mail.peekNewMail, !(focus.isActive && focus.doNotDisturb),
                ClaudeSessions.shared.approval == nil
            else { return }
            notch.peek(message)
        }
        mail.start()
        #if DEBUG
            // `-mailPeekDemo YES`: peek with a sample message, for snapshots.
            if UserDefaults.standard.bool(forKey: "mailPeekDemo") {
                notch.peek(
                    MailMessage(
                        uid: 0, threadId: nil, senderName: "Sanne de Vries",
                        senderAddress: "sanne@example.com",
                        subject: "Rooster week 45 · kun je dinsdag ruilen met donderdag?",
                        date: .now, isRead: false))
            }
        #endif
    }

    // MARK: - Focus

    private func startFocus(notch: NotchController) {
        let focus = FocusStore.shared
        focus.$phase
            .map { phase in
                switch phase {
                case .running, .paused: true
                case .idle, .finished: false
                }
            }
            .removeDuplicates()
            // @Published fires before the new value is stored; let the wings appear after.
            .receive(on: RunLoop.main)
            .sink { active in notch.report(.focus, active ? .focus : nil) }
            .store(in: &subscriptions)
        // Never over a permission request: the panel stays on the question until it is answered.
        focus.onFinished = {
            guard ClaudeSessions.shared.approval == nil else { return }
            notch.expand(to: .focus, byItself: true)
        }
        #if DEBUG
            // `-focusStart YES`: start a session at launch, for snapshots of the running timer.
            if UserDefaults.standard.bool(forKey: "focusStart") { focus.start() }
        #endif
    }

    // MARK: - GitHub

    private func startGitHub(notch: NotchController) {
        let github = GitHubStore.shared
        // Blue count on the tab.
        github.$snapshot
            .combineLatest(github.$notifyReview)
            .map { snapshot, on in on ? snapshot.reviews.count : 0 }
            .removeDuplicates()
            .sink { count in notch.model.badges[.github] = count }
            .store(in: &subscriptions)
        // Every GitHub alert in its own place on the closed notch, none for a switched-off tab.
        // The places come from the alerts themselves (`RadarCompact.slot`), so a new kind shows
        // without a change here; a place that was filled last time and isn't now is emptied.
        var githubSlots: Set<ClosedNotchSlot> = []
        github.$alerts
            .removeDuplicates()
            .combineLatest(Preferences.shared.$hiddenTabs.map { !$0.contains(.github) }.removeDuplicates())
            // @Published fires before the new value is stored.
            .receive(on: RunLoop.main)
            .sink { alerts, tabOn in
                let bySlot = Dictionary(alerts.map { ($0.slot, $0) }, uniquingKeysWith: { first, _ in first })
                for slot in githubSlots.union(bySlot.keys) {
                    notch.report(slot, bySlot[slot].map { .status(StatusWings($0)) }, tabOn: tabOn)
                }
                githubSlots = Set(bySlot.keys)
            }
            .store(in: &subscriptions)
        // A trip is one place on the closed notch, whatever it shows inside.
        DepartureStore.shared.$output
            .removeDuplicates()
            .combineLatest(Preferences.shared.$hiddenTabs.map { !$0.contains(.departure) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { output, tabOn in
                notch.report(.departure, output.map { .status(StatusWings($0)) }, tabOn: tabOn)
            }
            .store(in: &subscriptions)
        // A jump to a GitHub alert while browsing ticks only when GitHub's ticks are on.
        notch.ticksOnJump = { slot in
            switch slot {
            case .ciFailed, .review, .comments, .ciRunning: github.tickAnimation
            default: true
            }
        }
        github.onEvent = { event in
            let focus = FocusStore.shared
            // Quiet while focusing with "Do not disturb", and never over a permission request.
            guard !(focus.isActive && focus.doNotDisturb), ClaudeSessions.shared.approval == nil,
                !Preferences.shared.hiddenTabs.contains(.github)
            else { return }
            switch event {
            case .checksFailed where github.notifyFailed:
                notch.flash(Theme.badge)
                if github.tickAnimation { notch.tick() }
            case .checksPassed where github.notifyPassed:
                notch.flash(Theme.ok)
            case .reviewRequested where github.notifyReview, .newActivity where github.notifyComments:
                if github.tickAnimation { notch.tick() }
            default:
                break
            }
        }
        github.start()
        DepartureStore.shared.start()
    }

    // MARK: - WHOOP

    private func startWhoop(notch: NotchController) {
        let whoop = WhoopStore.shared
        // The tab exists only while WHOOP is connected.
        whoop.$status
            .map { $0 != .notConnected }
            .removeDuplicates()
            .sink { connected in
                if connected {
                    Preferences.shared.unavailableTabs.remove(.whoop)
                } else {
                    Preferences.shared.unavailableTabs.insert(.whoop)
                }
            }
            .store(in: &subscriptions)
        whoop.$morningRecovery
            .removeDuplicates()
            .combineLatest(Preferences.shared.$hiddenTabs.map { !$0.contains(.whoop) }.removeDuplicates())
            // @Published fires before the new value is stored.
            .receive(on: RunLoop.main)
            .sink { recovery, tabOn in
                notch.report(.recovery, recovery.map { .status(StatusWings(recovery: $0)) }, tabOn: tabOn)
            }
            .store(in: &subscriptions)
        notch.model.$phase
            .combineLatest(notch.model.$openedByItself)
            .map { phase, byItself in phase == .expanded && !byItself }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { open in whoop.panelOpened(open) }
            .store(in: &subscriptions)
        whoop.onRecoveryReady = { recovery in
            let focus = FocusStore.shared
            // Quiet while focusing with "Do not disturb", and never over a permission request.
            guard !(focus.isActive && focus.doNotDisturb), ClaudeSessions.shared.approval == nil,
                !Preferences.shared.hiddenTabs.contains(.whoop)
            else { return }
            notch.flash(WhoopColors.zone(recovery.score))
        }
        whoop.start()
    }

    // MARK: - Docker

    private func startDocker(notch: NotchController) {
        let docker = DockerStore.shared
        // Docker needs no keys: once added, the tab exists and wisp listens to the engine.
        Preferences.shared.$addedIntegrations
            .map { $0.contains(.docker) }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { added in
                if added {
                    if Preferences.shared.unavailableTabs.contains(.docker) {
                        Preferences.shared.placeTab(.docker, after: .github)
                    }
                    Preferences.shared.unavailableTabs.remove(.docker)
                    docker.start()
                } else {
                    Preferences.shared.unavailableTabs.insert(.docker)
                    docker.stop()
                }
            }
            .store(in: &subscriptions)
        // Each Docker alert in its own place on the closed notch, none for a switched-off tab.
        var dockerSlots: Set<ClosedNotchSlot> = []
        docker.$alerts
            .removeDuplicates()
            .combineLatest(Preferences.shared.$hiddenTabs.map { !$0.contains(.docker) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { alerts, tabOn in
                let bySlot = Dictionary(alerts.map { ($0.slot, $0) }, uniquingKeysWith: { first, _ in first })
                for slot in dockerSlots.union(bySlot.keys) {
                    notch.report(slot, bySlot[slot].map { .status(StatusWings($0)) }, tabOn: tabOn)
                }
                dockerSlots = Set(bySlot.keys)
            }
            .store(in: &subscriptions)
        docker.onCrash = { crash in
            let focus = FocusStore.shared
            // Quiet while focusing with "Do not disturb", and never over a permission request.
            guard !(focus.isActive && focus.doNotDisturb), ClaudeSessions.shared.approval == nil,
                !Preferences.shared.hiddenTabs.contains(.docker)
            else { return }
            notch.peek(
                PeekAlert(
                    symbol: WispTab.docker.symbol, color: Theme.badge,
                    title: String(localized: "\(crash.name) crashed"),
                    context: [crash.project, String(localized: "exit \(crash.exitCode)")].compactMap { $0 }.joined(separator: " · "),
                    detail: crash.reason,
                    actions: [
                        .init(title: String(localized: "Restart"), primary: true) {
                            if let container = docker.containers.first(where: { $0.id == crash.containerID }) {
                                docker.restart(container)
                            }
                        },
                        .init(title: String(localized: "Logs")) {
                            docker.detailID = crash.containerID
                            notch.expand(to: .docker)
                        },
                    ]))
        }
        #if DEBUG
            // `-dockerPeekDemo YES`: the crash peek with a sample container.
            if UserDefaults.standard.bool(forKey: "dockerPeekDemo") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    docker.onCrash(
                        DockerCrash(
                            containerID: "demo", name: "api", project: "rihlah", exitCode: 1,
                            reason: "Error: ECONNREFUSED 172.18.0.2:5432", time: Date()))
                }
            }
        #endif
    }

    // MARK: - Vercel

    private func startVercel(notch: NotchController) {
        let vercel = VercelStore.shared
        // The tab exists once Vercel is added, so a token can be pasted in it (board 17.2).
        Preferences.shared.$addedIntegrations
            .map { $0.contains(.vercel) }
            .combineLatest(vercel.$status.map { $0 != .notConnected })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available {
                    if Preferences.shared.unavailableTabs.contains(.vercel) {
                        Preferences.shared.placeTab(.vercel, after: .github)
                    }
                    Preferences.shared.unavailableTabs.remove(.vercel)
                } else {
                    Preferences.shared.unavailableTabs.insert(.vercel)
                }
            }
            .store(in: &subscriptions)
        var vercelSlots: Set<ClosedNotchSlot> = []
        vercel.$alerts
            .removeDuplicates()
            .combineLatest(Preferences.shared.$hiddenTabs.map { !$0.contains(.vercel) }.removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { alerts, tabOn in
                let bySlot = Dictionary(alerts.map { ($0.slot, $0) }, uniquingKeysWith: { first, _ in first })
                for slot in vercelSlots.union(bySlot.keys) {
                    notch.report(slot, bySlot[slot].map { .status(StatusWings($0)) }, tabOn: tabOn)
                }
                vercelSlots = Set(bySlot.keys)
            }
            .store(in: &subscriptions)
        vercel.onFailed = { deployment, reason in
            let focus = FocusStore.shared
            // Quiet while focusing with "Do not disturb", and never over a permission request.
            guard !(focus.isActive && focus.doNotDisturb), ClaudeSessions.shared.approval == nil,
                !Preferences.shared.hiddenTabs.contains(.vercel)
            else { return }
            notch.peek(
                PeekAlert(
                    symbol: WispTab.vercel.symbol, color: Theme.badge,
                    title: String(localized: "\(deployment.project) failed"), context: deployment.environment,
                    detail: reason,
                    actions: [
                        .init(title: String(localized: "Log"), primary: true) {
                            vercel.detailID = deployment.id
                            notch.expand(to: .vercel)
                        },
                        .init(title: String(localized: "Redeploy")) { vercel.redeploy(deployment) },
                    ]))
        }
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "vercelDemo") {
                vercel.startDemo()
                Preferences.shared.unavailableTabs.remove(.vercel)
                return
            }
        #endif
        vercel.start()
    }

    /// `wisp://oauth/whoop?…`: a browser sign-in coming back.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { _ = WhoopStore.shared.handle(url) }
    }

    // MARK: - Music

    private func startMusic(notch: NotchController) {
        let player = NowPlaying.shared
        let spectrum = Spectrum.shared

        player.$isActive
            .removeDuplicates()
            .sink { active in notch.report(.music, active ? .music : nil) }
            .store(in: &subscriptions)

        // The spectrum follows what plays and stops when it pauses.
        player.$track
            .map { ($0?.sourceBundleId, $0?.isPlaying == true) }
            .removeDuplicates { $0 == $1 }
            .sink { source, playing in spectrum.setPlayback(source: source, playing: playing) }
            .store(in: &subscriptions)

        Preferences.shared.$hiddenMusicSources
            .dropFirst()
            .removeDuplicates()
            // @Published fires before the new value is stored.
            .receive(on: RunLoop.main)
            .sink { _ in player.sourcesChanged() }
            .store(in: &subscriptions)

        // The closed-notch wings show the mini-spectrum only while the music wings are what
        // the notch really shows (no focus session or status on top), if it isn't switched off.
        notch.model.$alerts
            .combineLatest(notch.model.$phase, notch.model.$pager.map(\.visible).removeDuplicates())
            .combineLatest(Preferences.shared.$miniSpectrum)
            // @Published fires before the new value is stored, and `wings` reads what is stored.
            .receive(on: RunLoop.main)
            .map { _, mini in mini && notch.model.isCollapsed && notch.model.wings == .music }
            .removeDuplicates()
            .sink { visible in spectrum.setVisible(visible, by: "wings") }
            .store(in: &subscriptions)

        player.start()
    }

    // MARK: - Menu bar

    /// wisp shows no menu bar, but ⌘X, ⌘C, ⌘V and ⌘A reach a text field through this menu.
    private func setUpEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let main = NSMenu()
        main.addItem(item)
        NSApp.mainMenu = main
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A template in the asset catalog, so macOS colours it for the menu bar.
        let icon = NSImage(named: "MenuBarIcon")
        icon?.accessibilityDescription = "wisp"
        item.button?.image = icon

        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Open wisp"), action: #selector(openNotch), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit wisp"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for menuItem in menu.items where menuItem.action != #selector(NSApplication.terminate(_:)) {
            menuItem.target = self
        }
        item.menu = menu
        statusItem = item
    }

    @objc private func openNotch() {
        notch?.expand()
    }

    // MARK: - Settings window

    @objc private func openSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: .shared))
            // The page fills the window, title bar included; don't let SwiftUI add its height.
            host.sizingOptions = []
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.appearance = NSAppearance(named: .darkAqua)
            window.title = String(localized: "Settings — wisp")
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 760, height: 620))
            window.center()
            settingsWindow = window
            // A day chosen with *See history ›* is for that visit; next time History opens on today.
            NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { _ in
                MainActor.assumeIsolated { SettingsNavigation.shared.focusDay = nil }
            }
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
        /// Draws the Settings window into a PNG (see `-settingsPage`), also on a locked screen:
        /// while snapshotting the pages leave out their scroll view, which `cacheDisplay` can't draw.
        private func snapshotSettings(to url: URL) {
            guard let view = settingsWindow?.contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
    #endif
}
