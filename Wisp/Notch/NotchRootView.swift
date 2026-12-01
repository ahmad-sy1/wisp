import SwiftUI

/// Root of the notch window: a black shape that grows from the notch into the panel.
struct NotchRootView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs: Preferences
    @ObservedObject var player: NowPlaying = .shared
    @ObservedObject var spectrum: Spectrum = .shared
    @ObservedObject var focus: FocusStore = .shared

    var body: some View {
        let size = model.shapeSize
        let shape = NotchShape(bottomRadius: model.bottomRadius)

        ZStack(alignment: .top) {
            shape.fill(Theme.panel)

            if model.isCollapsed {
                ClosedNotchStrip(model: model, prefs: prefs, player: player, spectrum: spectrum, focus: focus)
            }

            if model.isCollapsed && model.pager.showsDots(hovering: model.hovering) {
                PageDots(pager: model.pager, reduceMotion: model.reduceMotion)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, Theme.pageDotBottom)
                    .transition(.opacity)
            }

            if let flash = model.flash {
                shape.fill(flash.opacity(0.4))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if model.phase == .peek, let peek = model.peek {
                Group {
                    switch peek {
                    case .mail(let mail): MailPeek(mail: mail, model: model)
                    case .alert(let alert): AlertPeek(alert: alert, model: model)
                    }
                }
                .frame(width: Theme.peekWidth, height: Theme.peekHeight)
                .transition(.opacity.animation(.easeOut(duration: 0.18).delay(0.08)))
            }

            if model.isExpanded {
                ExpandedPanel(model: model)
                    .frame(width: Theme.panelWidth, height: Theme.panelHeight)
                    .transition(.opacity.animation(.easeOut(duration: 0.18).delay(0.08)))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture {
            if model.isCollapsed { model.onTapCollapsed() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(prefs.accent.color)
        .preferredColorScheme(.dark)
    }
}

/// The closed notch's alerts side by side. The one that shows sits on the camera; while the
/// fingers drag, it and its neighbour slide along. What passes under the camera can't be seen
/// (there are no pixels), so each wing looks like its own little carousel. Only the alerts in
/// view are drawn, so a spinner or a timer off screen doesn't run.
private struct ClosedNotchStrip: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs: Preferences
    @ObservedObject var player: NowPlaying
    @ObservedObject var spectrum: Spectrum
    @ObservedObject var focus: FocusStore

    var body: some View {
        let pager = model.pager
        let drawn = model.reduceMotion ? (pager.pages.isEmpty ? [] : [pager.index]) : pager.drawnPages
        ZStack(alignment: .top) {
            ForEach(drawn, id: \.self) { i in
                let page = pager.pages[i]
                if let wings = model.alerts[page.slot] {
                    content(wings, wing: page.wing, settled: i == pager.index && !pager.isDragging)
                        .frame(width: model.notchSize.width + 2 * page.wing)
                        .offset(x: model.reduceMotion ? 0 : pager.offset(of: i))
                        .id(page.slot)
                        .transition(.opacity)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(pager.pages.count > 1 ? Text("\(pager.index + 1) of \(pager.pages.count)") : Text(verbatim: ""))
    }

    @ViewBuilder
    private func content(_ wings: NotchModel.Wings, wing: CGFloat, settled: Bool) -> some View {
        let height = model.notchSize.height
        switch wings {
        case .focus:
            FocusWings(focus: focus, color: prefs.accent.color, height: height, wing: wing)
        case .status(let status):
            StatusWingsView(status: status, height: height)
        case .music:
            if let track = player.track {
                // The live spectrum only for music that has settled in view.
                MusicWings(
                    track: track, levels: settled && spectrum.isRunning && prefs.miniSpectrum ? spectrum.levels : nil,
                    height: height, wing: wing)
            }
        case .mail:
            MailWings(count: model.unreadCount, height: height, wing: wing)
        }
    }
}

/// One dot per alert under the camera, in the list's order; the one that shows is white, the
/// others faint, and during a swipe the opacity follows the fingers. Not clickable.
private struct PageDots: View {
    let pager: NotchPager
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: Theme.pageDotGap) {
            ForEach(Array(pager.pages.enumerated()), id: \.element.slot) { i, _ in
                Circle()
                    .fill(Theme.textPrimary)
                    .frame(width: Theme.pageDot, height: Theme.pageDot)
                    .opacity(pager.dotOpacity(i, inactive: Theme.pageDotInactiveOpacity, reduceMotion: reduceMotion))
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Live activity on the closed notch (board 9.6): artwork left of the camera, a mini
/// spectrum of 8 bands right of it. Without spectrum access the bars are decorative.
private struct MusicWings: View {
    let track: NowPlayingTrack
    let levels: SpectrumLevels?
    let height: CGFloat
    let wing: CGFloat

    var body: some View {
        let art = max(14, height - 12)
        HStack(spacing: 0) {
            Artwork(image: track.artwork, size: art, corner: 5, isVideo: track.isVideo)
                .opacity(track.isPlaying ? 1 : 0.55)
                .frame(width: wing)
            Spacer(minLength: 0)
            Group {
                if let levels, track.isPlaying {
                    MiniSpectrum(levels: levels)
                } else {
                    Equalizer(playing: track.isPlaying, barWidth: 2.5, spacing: 2)
                }
            }
            .frame(width: wing, height: min(14, art * 0.7))
        }
        .padding(.horizontal, 3)
        .frame(height: height)
    }
}

/// A running focus session on the closed notch: a small ring left of the camera, the
/// time left right of it. Ticks once a second while it runs; frozen while paused.
private struct FocusWings: View {
    @ObservedObject var focus: FocusStore
    let color: Color
    let height: CGFloat
    let wing: CGFloat

    var body: some View {
        if focus.phase.isRunning {
            TimelineView(.periodic(from: .now, by: 1)) { context in wings(now: context.date) }
        } else {
            wings(now: .now)
        }
    }

    private func wings(now: Date) -> some View {
        let running = focus.phase.isRunning
        let ring = max(12, height - 16)
        return HStack(spacing: 0) {
            FocusRing(
                progress: focus.progress(at: now), color: running ? color : Theme.textSecondary,
                lineWidth: 2.5
            ) { EmptyView() }
            .frame(width: ring, height: ring)
            .frame(width: wing)
            Spacer(minLength: 0)
            Text(verbatim: FocusClock.text(focus.remaining(at: now)))
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(running ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .frame(width: wing)
        }
        .padding(.horizontal, 3)
        .frame(height: height)
    }
}

/// Eight thin green capsules, centred vertically like the board, drawn in one Canvas pass.
private struct MiniSpectrum: View {
    @ObservedObject var levels: SpectrumLevels

    var body: some View {
        let bands = levels.miniBands
        Canvas { context, size in
            let width: CGFloat = 2
            let gap: CGFloat = 1.5
            let total = CGFloat(bands.count) * width + CGFloat(bands.count - 1) * gap
            let x0 = (size.width - total) / 2
            for (i, level) in bands.enumerated() {
                let height = max(3, size.height * CGFloat(level))
                let rect = CGRect(
                    x: x0 + CGFloat(i) * (width + gap), y: (size.height - height) / 2,
                    width: width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(Theme.ok))
            }
        }
    }
}

/// Square top edge (flush with the screen), rounded bottom corners.
struct NotchShape: Shape {
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, rect.width / 2, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Tab bar on top, one fixed-height content area below. Tabs never grow the panel:
/// lists scroll inside the content area instead.
struct ExpandedPanel: View {
    @ObservedObject var model: NotchModel
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var docker = DockerStore.shared
    @ObservedObject private var vercel = VercelStore.shared

    var body: some View {
        VStack(spacing: Theme.tabBarGap) {
            header
                .frame(height: Theme.tabBarHeight)

            TabContent(tab: model.tab, openSettings: model.onOpenSettings)
                .frame(height: Theme.contentHeight)
                .id(model.tab)
                .transition(.opacity)
        }
        .padding(.top, Theme.panelTopInset)
        .padding(.horizontal, Theme.panelInset)
        .padding(.bottom, Theme.panelInset)
        .foregroundStyle(Theme.textPrimary)
        .overlay(alignment: .topLeading) { moreMenu }
    }

    /// The tab bar, or the back bar of a detail view that takes its place.
    @ViewBuilder private var header: some View {
        if model.tab == .docker, docker.detailID != nil {
            DockerDetailBar(store: docker)
        } else if model.tab == .vercel, vercel.detailID != nil {
            VercelDetailBar(store: vercel)
        } else {
            TabBar(model: model)
        }
    }

    /// Under the *More* button, inside the panel, above a layer that closes it on a click.
    @ViewBuilder private var moreMenu: some View {
        let layout = TabBarLayout.split(prefs.visibleTabs)
        if model.moreOpen, !layout.more.isEmpty {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.moreOpen = false }
                MoreTabsMenu(model: model, tabs: layout.more) {
                    model.moreOpen = false
                    SettingsNavigation.shared.page = .notch
                    model.onOpenSettings()
                }
                .padding(.top, Theme.panelTopInset + Theme.tabBarHeight + 4)
                .padding(.leading, Theme.panelInset + CGFloat(layout.front.count) * (Theme.tabSize.width + 2))
            }
        }
    }
}
