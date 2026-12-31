import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Owns the notch window and drives collapse/expand.
///
/// The window is always exactly as big as what is drawn (plus a small hover margin
/// when collapsed), so nothing around the notch is blocked and no polling is needed:
/// hover comes from a tracking area, clicks from SwiftUI.
@MainActor
final class NotchController {
    let model = NotchModel()
    var openSettings: () -> Void = {}
    /// False while something needs an answer (a permission request): stay open.
    var canCollapse: () -> Bool = { true }
    /// True while the closed notch must stay still: focus with *Do not disturb*, or a
    /// permission request. No browsing then.
    var isQuiet: () -> Bool = { false }
    /// Whether an urgent alert that takes you to it while browsing ticks: GitHub's own setting
    /// decides for GitHub alerts.
    var ticksOnJump: (ClosedNotchSlot) -> Bool = { _ in true }

    private var geometry = NotchGeometry.current()
    private let panel: NotchPanel
    private var collapseWork: DispatchWorkItem?
    private var flashEnd: DispatchWorkItem?
    /// Opened with the shortcut: stays until the shortcut, Esc or a click elsewhere.
    private var keyboardOpen = false
    private var outsideClickMonitors: [Any] = []
    /// What every feature reported; the model gets it only on a screen with a notch.
    private var reported = ClosedNotchList<NotchModel.Wings>()
    private var scrollReader = NotchScrollReader()
    /// Brings the most important alert back a few seconds after the mouse left.
    private var returnWork: DispatchWorkItem?
    /// A tick is under way.
    private var ticking = false
    /// Asked of the window, not remembered from enter and exit events: those don't come
    /// when the window changes size under a mouse that stands still. `NSMouseInRect`: on the
    /// top row of pixels the mouse is at maxY, which `contains` leaves out.
    private var mouseInside: Bool { NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) }

    private let openSpring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    private let closeSpring = Animation.spring(response: 0.32, dampingFraction: 0.95)

    private var statusTapHandlers: [(StatusWings) -> Void] = []

    /// Hears which closed-notch status was clicked, before the panel opens on its tab.
    func onStatusTap(_ handler: @escaping (StatusWings) -> Void) {
        statusTapHandlers.append(handler)
    }

    init() {
        panel = NotchPanel(frame: .zero)
        applyGeometry()

        let host = NotchHostingView(rootView: NotchRootView(model: model, prefs: .shared))
        host.onMouseEntered = { [weak self] in self?.mouseEntered() }
        host.onMouseExited = { [weak self] in self?.mouseExited() }
        host.onScroll = { [weak self] in self?.scrolled($0) ?? false }
        panel.contentView = host

        model.onTapCollapsed = { [weak self] in
            guard let self else { return }
            // A click opens the tab of the alert that shows.
            switch self.model.wings {
            case .status(let status)?:
                for handler in self.statusTapHandlers { handler(status) }
                self.expand(to: status.tab)
            case .focus?: self.expand(to: .focus)
            case .music?: self.expand(to: .music)
            case .mail?: self.expand(to: .mail)
            case nil: self.expand()
            }
        }
        model.onCollapse = { [weak self] in self?.collapse() }
        model.onOpenSettings = { [weak self] in
            self?.collapse()
            self?.openSettings()
        }

        panel.onKey = { [weak self] in self?.handleKey($0) ?? false }
        panel.onEscape = { [weak self] in self?.collapse() }

        panel.setFrame(collapsedFrame, display: true)
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
    }

    // MARK: - Open / close

    /// `byItself`: an event opens the panel, not the person. One you already opened stays yours.
    func expand(to tab: WispTab? = nil, byItself: Bool = false) {
        if !byItself || !model.isExpanded { model.openedByItself = byItself }
        collapseWork?.cancel()
        backToFirst()
        if let tab { model.tab = tab }
        // A tab switched off in Settings, or of a service that isn't connected, doesn't open;
        // Home always can.
        if !Preferences.shared.visibleTabs.contains(model.tab) { model.tab = .home }
        guard !model.isExpanded else {
            // The cancel above must not leave it open for good.
            if !keyboardOpen { scheduleCollapse(after: 4) }
            return
        }
        panel.setFrame(
            geometry.frame(for: CGSize(width: Theme.panelWidth, height: Theme.panelHeight)),
            display: true)
        withAnimation(openSpring) {
            model.phase = .expanded
            model.hovering = false
        }
        // Opened from the menu or by an event: close again unless the mouse comes in. Always
        // scheduled: a mouse already there sends no enter, and so maybe no exit either.
        if !keyboardOpen { scheduleCollapse(after: 4) }
    }

    func collapse() {
        model.moreOpen = false
        collapseWork?.cancel()
        guard !model.isCollapsed, canCollapse() else { return }
        endKeyboardOpen()
        withAnimation(closeSpring) {
            model.phase = .collapsed
        } completion: { [weak self] in
            guard let self, self.model.isCollapsed else { return }
            self.model.peek = nil
            self.panel.setFrame(self.collapsedFrame, display: true)
            self.giveBackKeyboard()
        }
    }

    /// Peeks out with a new message (board 8) and closes again after a few seconds,
    /// unless the mouse is on it. Only from closed: an open panel isn't interrupted.
    func peek(_ mail: MailMessage) {
        show(.mail(mail), for: 6)
    }

    /// Peeks out with an alert (a crashed container, a failed deploy). It stays a little longer
    /// than mail: there is something to do.
    func peek(_ alert: PeekAlert) {
        show(.alert(alert), for: 8)
    }

    private func show(_ peek: NotchModel.Peek, for seconds: TimeInterval) {
        guard model.isCollapsed else { return }
        collapseWork?.cancel()
        backToFirst()
        model.peek = peek
        panel.setFrame(geometry.frame(for: CGSize(width: Theme.peekWidth, height: Theme.peekHeight)), display: true)
        withAnimation(openSpring) {
            model.phase = .peek
            model.hovering = false
        }
        scheduleCollapse(after: seconds)
    }

    /// The global shortcut: opens (a peek too) ready for the keyboard, or closes.
    func toggleFromKeyboard() {
        guard !model.isExpanded else { return collapse() }
        keyboardOpen = true
        expand()
        panel.makeKey()
        // Only while open, and they only see clicks: nothing runs on the closed notch.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        let global = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.collapse() }
        }
        // Clicks in wisp's own windows, such as Settings, don't reach the global one.
        let local = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated {
                if event.window !== self?.panel { self?.collapse() }
            }
            return event
        }
        outsideClickMonitors = [global, local].compactMap { $0 }
    }

    private func endKeyboardOpen() {
        keyboardOpen = false
        outsideClickMonitors.forEach(NSEvent.removeMonitor)
        outsideClickMonitors = []
    }

    /// A key window keeps the keyboard even when it is only the closed notch; ordering it
    /// out for a moment hands typing back to the app you were in.
    private func giveBackKeyboard() {
        guard panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    /// ← and → walk through the tabs, Esc closes.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard model.isExpanded else { return false }
        switch Int(event.keyCode) {
        case kVK_Escape:
            collapse()
        case kVK_LeftArrow:
            moveTab(by: -1)
        case kVK_RightArrow:
            moveTab(by: 1)
        default:
            return false
        }
        return true
    }

    private func moveTab(by step: Int) {
        let tabs = Preferences.shared.visibleTabs
        guard let index = tabs.firstIndex(of: model.tab) else { return }
        let next = tabs[(index + step + tabs.count) % tabs.count]
        withAnimation(.easeInOut(duration: 0.18)) { model.tab = next }
    }

    #if DEBUG
        /// Draws the panel into a PNG. Unlike `screencapture` this also works while the
        /// screen is locked or asleep, so a coding agent can check its work at night.
        @discardableResult
        func snapshot(to url: URL) -> Bool {
            guard let view = panel.contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { return false }
            view.cacheDisplay(in: view.bounds, to: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else { return false }
            return (try? png.write(to: url)) != nil
        }
    #endif

    #if DEBUG
        /// `-swipeDemo 30`: drags the closed notch's alerts that many points, as fingers would,
        /// and leaves them there (for snapshots in the middle of a swipe). `-swipeDemoEnd YES`
        /// lifts the fingers too.
        func demoSwipe(_ points: CGFloat, lift: Bool) {
            var pager = model.pager
            pager.dragBegan()
            pager.dragChanged(by: points)
            model.pager = pager
            panel.setFrame(collapsedFrame, display: true)
            if lift {
                pager.dragEnded()
                changeClosed(alerts: model.alerts, pager: pager)
            }
        }
    #endif

    /// A feature fills its place in the closed notch's list while it is active, and empties it
    /// with nil when it isn't. The notch decides what shows; the order is `ClosedNotchSlot`'s.
    func report(_ slot: ClosedNotchSlot, _ wings: NotchModel.Wings?, tabOn: Bool = true) {
        reported.set(slot, wings, tabOn: tabOn)
        showReported()
    }

    private func showReported() {
        let alerts = model.hasNotch ? reported : ClosedNotchList()
        var pager = model.pager
        pager.setQuiet(isQuiet())
        let jumped = pager.update(model.pages(for: alerts))
        changeClosed(alerts: alerts, pager: pager)
        // An urgent alert took you to it while you browsed: the usual tick says so.
        if let jumped, ticksOnJump(jumped) { tick() }
    }

    /// The notch drops 2 pt and springs back, once per event. Two reasons at the same moment
    /// (a GitHub event and the jump to it) give one tick.
    func tick() {
        guard model.isCollapsed, !ticking else { return }
        ticking = true
        withAnimation(.spring(response: 0.16, dampingFraction: 0.5)) { model.tickOffset = 2 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { self?.model.tickOffset = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.ticking = false }
    }

    /// A short flash of colour over the closed notch. A new flash gets its full time, and a
    /// failure that is still showing isn't replaced by a pass from the same moment.
    func flash(_ color: Color) {
        guard model.isCollapsed else { return }
        if model.flash == Theme.badge && color != Theme.badge { return }
        flashEnd?.cancel()
        withAnimation(.easeOut(duration: 0.12)) { model.flash = color }
        let end = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.45)) { self?.model.flash = nil }
        }
        flashEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: end)
    }

    /// Changes what the wings show. Growing: the window first, then the shape springs out into
    /// it. Shrinking: the shape first, then the window. Same size: only the content changes.
    /// A swipe that settles springs like opening and closing; Reduce Motion just switches.
    private func changeClosed(alerts: ClosedNotchList<NotchModel.Wings>, pager: NotchPager) {
        let oldAlerts = model.alerts
        let oldPager = model.pager
        guard oldAlerts != alerts || oldPager != pager else { return }
        func set(_ a: ClosedNotchList<NotchModel.Wings>, _ p: NotchPager) {
            model.alerts = a
            model.pager = p
        }
        let before = model.restingSize
        set(alerts, pager)
        let after = model.restingSize
        let room = collapsedFrame
        set(oldAlerts, oldPager)
        guard model.isCollapsed else {
            withAnimation(.easeInOut(duration: 0.2)) { set(alerts, pager) }
            return
        }
        if room.width > panel.frame.width { panel.setFrame(room, display: true) }
        let moved = oldPager.index != pager.index || oldPager.isDragging != pager.isDragging
        let animation: Animation? =
            if model.reduceMotion && moved { nil } else if after.width > before.width {
                openSpring
            } else if after.width < before.width || moved { closeSpring } else { .easeInOut(duration: 0.2) }
        withAnimation(animation) {
            set(alerts, pager)
        } completion: { [weak self] in
            guard let self, self.model.isCollapsed, !self.model.pager.isDragging else { return }
            self.panel.setFrame(self.collapsedFrame, display: true)
        }
    }

    // MARK: - Browsing

    /// A scroll on the closed notch. The window only gets scrolls while the mouse is on it, so
    /// scrolls anywhere else stay with the other apps.
    private func scrolled(_ event: NSEvent) -> Bool {
        guard model.isCollapsed else { return false }
        guard !event.phase.contains(.mayBegin) else { return true }
        // Quiet started or ended without the list changing (Do not disturb switched mid-session).
        let quiet = isQuiet()
        if model.pager.isQuiet != quiet { showReported() }
        if quiet { return true }
        let phase: NotchScrollEvent.Phase =
            if event.phase.contains(.began) { .began } else if event.phase.contains(.changed) {
                .changed
            } else if event.phase.contains(.ended) || event.phase.contains(.cancelled) { .ended } else { .none }
        let input = NotchScrollEvent(
            dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas,
            phase: phase, momentum: !event.momentumPhase.isEmpty, inverted: event.isDirectionInvertedFromDevice,
            time: event.timestamp)
        var pager = model.pager
        switch scrollReader.read(input) {
        case .none:
            break
        case .dragBegan:
            guard pager.canBrowse else { break }
            returnWork?.cancel()
            model.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            pager.dragBegan()
            model.pager = pager
            // Room for the widest alert, so the shape can follow the fingers without the window.
            panel.setFrame(collapsedFrame, display: true)
        case .drag(let delta):
            guard pager.isDragging else { break }
            pager.dragChanged(by: delta)
            // Straight to the fingers, no animation.
            model.pager = pager
        case .dragEnded:
            guard pager.isDragging else { break }
            let jumped = pager.dragEnded()
            changeClosed(alerts: model.alerts, pager: pager)
            if let jumped, ticksOnJump(jumped) { tick() }
        case .step(let delta):
            guard pager.canBrowse else { break }
            returnWork?.cancel()
            model.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            pager.step(by: delta)
            changeClosed(alerts: model.alerts, pager: pager)
        }
        return true
    }

    /// Shows the most important alert again. Opening the panel or a peek starts from there, and
    /// ends a swipe that was going: its last scrolls go to the panel, not to the closed notch.
    private func backToFirst(animated: Bool = false) {
        returnWork?.cancel()
        returnWork = nil
        var pager = model.pager
        if animated { pager.returnToFirst() } else { pager.stop() }
        if animated {
            changeClosed(alerts: model.alerts, pager: pager)
        } else {
            model.pager = pager
        }
    }

    private func scheduleReturn() {
        returnWork?.cancel()
        guard model.pager.needsReturn else { return }
        let work = DispatchWorkItem { [weak self] in self?.backToFirst(animated: true) }
        returnWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchPager.returnDelay, execute: work)
    }

    /// Close after the usual delay, unless the mouse is on the panel.
    func collapseSoon() {
        scheduleCollapse(after: Preferences.shared.closeDelay)
    }

    private func scheduleCollapse(after delay: TimeInterval) {
        collapseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Still on it (the window can grow under a mouse that doesn't move): look again.
            if self.mouseInside && !self.model.isCollapsed {
                self.scheduleCollapse(after: 1)
            } else {
                self.collapse()
            }
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Mouse

    private func mouseEntered() {
        collapseWork?.cancel()
        returnWork?.cancel()
        guard model.isCollapsed else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { model.hovering = true }
    }

    private func mouseExited() {
        if keyboardOpen { return }
        if !model.isCollapsed {
            scheduleCollapse(after: Preferences.shared.closeDelay)
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) { model.hovering = false }
            scheduleReturn()
        }
    }

    // MARK: - Geometry

    /// The closed notch plus a hover margin. During a swipe: room for the widest alert.
    private var collapsedFrame: NSRect {
        var n = model.restingSize
        if model.pager.isDragging { n.width = max(n.width, model.notchSize.width + 2 * model.widestWing) }
        let g = NotchModel.hoverGrow
        return geometry.frame(for: CGSize(width: n.width + g.width + 8, height: n.height + g.height + 2))
    }

    private func applyGeometry() {
        model.notchSize = geometry.notchSize
        model.hasNotch = geometry.hasNotch
    }

    private func screensChanged() {
        geometry = .current()
        applyGeometry()
        // The lid closed or opened: wings only make sense next to a real notch.
        showReported()
        let frame = model.isCollapsed ? collapsedFrame : geometry.frame(for: model.shapeSize)
        panel.setFrame(frame, display: true)
    }
}
