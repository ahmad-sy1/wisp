import AppKit
import SwiftUI

/// A status on the closed notch (design page 1): what matters left and right of the camera,
/// and nothing when nothing matters. Colour follows urgency.
struct StatusWings: Equatable {
    enum Icon: Equatable {
        case symbol(String, Color)
        /// A run is going.
        case spinner
        /// A symbol with a small dot next to it (a review request).
        case symbolDot(String, Color)
        /// Only words: the service's name in its colour (boards 22).
        case none
    }

    var icon: Icon
    var left: String
    var leftColor: Color = Theme.textPrimary
    var right: String
    var rightColor: Color = Theme.textSecondary
    /// An optional symbol before the right text (the rain cloud).
    var rightSymbol: String?
    /// The right side is a timer from this moment ("0:42"), drawn once a second.
    var rightTimer: Date?
    /// The tab a click on the notch opens.
    var tab: WispTab

    /// Free room between the text and the camera.
    private static let cameraGap: CGFloat = 8
    /// The most a wing may take. Keep statuses to a word or a number; the tab has the details.
    private static let maxWingWidth: CGFloat = 96

    /// Both wings get the same width because the window is centred on the camera, so the
    /// longest text sets both.
    var wingWidth: CGFloat {
        let leftText = WingText.width(left)
        // A timer gets room for "00:00" from the start, so the notch doesn't grow while it counts.
        let rightText = WingText.width(rightTimer == nil ? right : "00:00")
        let iconWidth: CGFloat =
            switch icon {
            case .symbolDot: 30
            case .none: 0
            default: 20
            }
        let rightIcon: CGFloat = rightSymbol == nil ? 0 : 18
        return min(Self.maxWingWidth, max(leftText + iconWidth, rightText + rightIcon) + Self.cameraGap).rounded(.up)
    }
}

struct StatusWingsView: View {
    let status: StatusWings
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                icon
                Text(verbatim: status.left)
                    .foregroundStyle(status.leftColor)
            }
            .frame(width: status.wingWidth, alignment: .leading)
            .padding(.leading, 12)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                if let symbol = status.rightSymbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(status.rightColor)
                }
                if let start = status.rightTimer {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(verbatim: Elapsed.clock(Int(context.date.timeIntervalSince(start))))
                            .foregroundStyle(status.rightColor)
                    }
                } else {
                    Text(verbatim: status.right)
                        .foregroundStyle(status.rightColor)
                }
            }
            .frame(width: status.wingWidth, alignment: .trailing)
            .padding(.trailing, 12)
        }
        .font(.system(size: 12, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: height)
    }

    @ViewBuilder
    private var icon: some View {
        switch status.icon {
        case .symbol(let name, let color):
            Image.wisp(name)
                .renderingMode(.template)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
        case .spinner:
            RunSpinner(size: 12)
        case .symbolDot(let name, let color):
            Image.wisp(name)
                .renderingMode(.template)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
            Circle().fill(color).frame(width: 6, height: 6)
        case .none:
            EmptyView()
        }
    }
}

/// A quarter of a ring that turns. Ten steps a second, so a running job on the closed notch
/// costs next to nothing; it only exists while a run is going.
struct RunSpinner: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let step = (context.date.timeIntervalSinceReferenceDate * 10).rounded(.down)
            ZStack {
                Circle().stroke(Theme.textSecondary.opacity(0.3), lineWidth: 1.75)
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(Theme.textPrimary, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                    .rotationEffect(.degrees(step.truncatingRemainder(dividingBy: 12) * 30))
            }
            .frame(width: size, height: size)
        }
        .accessibilityLabel(Text("Running"))
    }
}

extension StatusWings {
    /// The radar's indicator as wings (design page 1). Where it goes in the list is `RadarCompact.slot`.
    init(_ compact: RadarCompact) {
        switch compact {
        case .running(let completed, let total):
            self.init(
                icon: .spinner, left: "CI", right: "\(completed)/\(total)", tab: .github)
        case .failed(let pull):
            self.init(
                icon: .symbol("xmark.circle", Theme.badge), left: "CI", leftColor: Theme.badge,
                right: "#\(pull.number)", tab: .github)
        case .reviewRequested(_, let count):
            let symbol = WispTab.github.symbol
            if count == 1 {
                self.init(
                    icon: .symbolDot(symbol, Theme.info), left: "", right: String(localized: "Review"),
                    rightColor: Theme.textPrimary, tab: .github)
            } else {
                self.init(
                    icon: .symbol(symbol, Theme.info), left: "\(count)", leftColor: Theme.info,
                    right: String(localized: "Reviews"), rightColor: Theme.textPrimary, tab: .github)
            }
        case .newActivity(let pull, let count):
            self.init(
                icon: .symbolDot(WispTab.github.symbol, Theme.warning), left: "#\(pull.number)",
                right: "\(count)", rightColor: Theme.textPrimary, rightSymbol: "text.bubble", tab: .github)
        }
    }
}

extension StatusWings {
    /// Docker on the closed notch (board *Dichte notch · statussen*): a cube and a count, or a
    /// spinner and how much of a Compose project is ready. Where it goes is `DockerCompact.slot`.
    init(_ compact: DockerCompact) {
        switch compact {
        case .crashed(let count):
            self.init(
                icon: .symbol(WispTab.docker.symbol, Theme.badge), left: "", right: "\(count)", rightColor: Theme.redText,
                tab: .docker)
        case .unhealthy(let count):
            self.init(
                icon: .symbol(WispTab.docker.symbol, Theme.warning), left: "", right: "\(count)", rightColor: Theme.warning,
                tab: .docker)
        case .starting(let ready, let total):
            self.init(icon: .spinner, left: "", right: "\(ready)/\(total)", rightColor: Theme.textPrimary, tab: .docker)
        }
    }
}

extension DockerCompact {
    var slot: ClosedNotchSlot {
        switch self {
        case .crashed: .dockerCrashed
        case .unhealthy: .dockerUnhealthy
        case .starting: .dockerStarting
        }
    }
}

extension StatusWings {
    /// Vercel on the closed notch (board 17.3): a red *fail* until you look, a green *live* for
    /// ten seconds, and a spinner with the build's time. Where it goes is `VercelCompact.slot`.
    init(_ compact: VercelCompact) {
        let cloud = WispTab.vercel.symbol
        switch compact {
        case .failed:
            self.init(
                icon: .symbol(cloud, Theme.badge), left: "", right: String(localized: "fail"), rightColor: Theme.redText,
                tab: .vercel)
        case .live:
            self.init(
                icon: .symbol(cloud, Theme.ok), left: "", right: String(localized: "live"), rightColor: Theme.ok, tab: .vercel)
        case .building(let since):
            self.init(
                icon: .spinner, left: "", right: "", rightColor: Theme.textPrimary, rightTimer: since, tab: .vercel)
        }
    }
}

extension VercelCompact {
    var slot: ClosedNotchSlot {
        switch self {
        case .failed: .deployFailed
        case .live: .deployLive
        case .building: .deployBuilding
        }
    }
}

extension StatusWings {
    /// This morning's recovery, in the colour of its zone.
    init(recovery: WhoopToday.Recovery) {
        self.init(
            icon: .none, left: String(localized: "Recovery"), right: "\(recovery.score)%",
            rightColor: WhoopColors.zone(recovery.score), tab: .whoop)
    }
}
