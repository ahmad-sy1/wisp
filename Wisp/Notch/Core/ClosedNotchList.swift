/// A place in the closed notch's list. The order of the cases is the order of importance, and
/// this is the only place that order lives: a feature only says which place it fills.
///
/// Departure is one place, whatever it shows inside (countdown, delay, traffic, rain).
enum ClosedNotchSlot: Int, CaseIterable, Comparable, Sendable {
    case focus
    case departure
    case bookingSoon
    case ciFailed
    case deployFailed
    case dockerCrashed
    case dockerUnhealthy
    case paymentFailed
    case emailBounced
    case review
    case comments
    case deployLive
    case recovery
    case music
    case ciRunning
    case deployBuilding
    case dockerStarting
    case paymentReceived
    case mail

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// An urgent alert that arrives while you browse the list takes you to it. Music, a run
    /// going, a build, a deploy that went live, this morning's recovery, a Compose project starting and unread mail wait
    /// their turn.
    var isUrgent: Bool {
        switch self {
        case .focus, .departure, .bookingSoon, .ciFailed, .deployFailed, .dockerCrashed, .dockerUnhealthy, .paymentFailed, .emailBounced,
            .review,
            .comments:
            true
        case .deployLive, .recovery, .music, .ciRunning, .deployBuilding, .dockerStarting, .paymentReceived, .mail: false
        }
    }
}

/// Everything that wants to stay on the closed notch right now, most important first.
///
/// A feature fills its place while it is active and empties it when it isn't; the notch shows
/// what comes first. Short-lived things (the mail peek, a tick, a flash) aren't in it.
struct ClosedNotchList<Content: Equatable>: Equatable {
    struct Entry: Equatable {
        let slot: ClosedNotchSlot
        let content: Content
    }

    private var contents: [ClosedNotchSlot: Content] = [:]

    init() {}

    /// Fills `slot`, or empties it with nil. A feature whose tab is switched off stays quiet.
    mutating func set(_ slot: ClosedNotchSlot, _ content: Content?, tabOn: Bool = true) {
        contents[slot] = tabOn ? content : nil
    }

    subscript(slot: ClosedNotchSlot) -> Content? { contents[slot] }

    var entries: [Entry] {
        ClosedNotchSlot.allCases.compactMap { slot in contents[slot].map { Entry(slot: slot, content: $0) } }
    }

    /// What the closed notch shows.
    var top: Entry? { entries.first }

    var isEmpty: Bool { contents.isEmpty }
}
