import Foundation

/// One email your app sent through Resend.
struct ResendEmail: Identifiable, Equatable, Sendable {
    /// Where it got to, from Resend's `last_event`.
    enum Outcome: Equatable, Sendable {
        case delivered
        case bounced
        /// Marked as spam by the recipient.
        case complained
        /// Rejected before sending (`failed`, `suppressed`, `canceled`).
        case failed
        /// On its way (`queued`, `scheduled`, `sent`, `delivery_delayed`).
        case sending

        init(event: String?) {
            switch event {
            case "delivered", "opened", "clicked": self = .delivered
            case "bounced": self = .bounced
            case "complained": self = .complained
            case "failed", "suppressed", "canceled": self = .failed
            default: self = .sending
            }
        }

        /// Counts as *bounced* in the tab and on the closed notch.
        var isBounce: Bool { self == .bounced || self == .failed }
    }

    let id: String
    let to: [String]
    let subject: String
    let created: Date
    let outcome: Outcome
}

/// All emails or only the bounced ones (the switch in board 18).
enum ResendFilter: String, CaseIterable, Sendable {
    case all, bounced
}

/// The last 24 hours, for the tab and the Home tile.
struct ResendSummary: Equatable, Sendable {
    static let window: TimeInterval = 24 * 3600

    let sent: Int
    let delivered: Int
    let bounced: Int
    /// Newest first.
    let recent: [ResendEmail]

    init(emails: [ResendEmail], now: Date) {
        let start = now.addingTimeInterval(-Self.window)
        let inWindow = emails.filter { $0.created >= start }.sorted { $0.created > $1.created }
        sent = inWindow.count
        delivered = inWindow.filter { $0.outcome == .delivered }.count
        bounced = inWindow.filter { $0.outcome.isBounce }.count
        recent = inWindow
    }

    func shown(_ filter: ResendFilter) -> [ResendEmail] {
        filter == .all ? recent : recent.filter { $0.outcome.isBounce }
    }
}

/// Which bounces are new since you looked. The first answer after connecting counts as seen.
struct ResendWatch: Equatable, Sendable {
    /// IDs of bounced emails you've seen; `nil` until the first answer.
    var seen: Set<String>?

    mutating func newBounces(in emails: [ResendEmail]) -> [ResendEmail] {
        let bounced = emails.filter { $0.outcome.isBounce }
        guard let seen else {
            self.seen = Set(bounced.map(\.id))
            return []
        }
        return bounced.filter { !seen.contains($0.id) }.sorted { $0.created > $1.created }
    }

    /// You looked: every bounce in `emails` is seen. IDs that left the list are forgotten.
    mutating func acknowledge(_ emails: [ResendEmail]) {
        let current = Set(emails.map(\.id))
        seen = (seen ?? []).intersection(current).union(emails.filter { $0.outcome.isBounce }.map(\.id))
    }
}

enum ResendParser {
    struct Page: Sendable {
        let emails: [ResendEmail]
        let hasMore: Bool
    }

    private struct Wire: Decodable {
        struct Email: Decodable {
            let id: String
            let to: [String]?
            let subject: String?
            let created_at: String
            let last_event: String?
        }
        let data: [Email]
        let has_more: Bool?
    }

    static func emails(_ data: Data) throws -> Page {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        let emails = wire.data.compactMap { email -> ResendEmail? in
            guard let created = date(email.created_at) else { return nil }
            return ResendEmail(
                id: email.id, to: email.to ?? [], subject: email.subject ?? "", created: created,
                outcome: ResendEmail.Outcome(event: email.last_event))
        }
        return Page(emails: emails, hasMore: wire.has_more ?? false)
    }

    /// Resend writes "2026-12-02 00:08:13.577000+00" (Postgres style), not ISO 8601.
    static func date(_ text: String) -> Date? {
        if let iso = KeyedDate.parse(text) { return iso }
        var value = text.replacingOccurrences(of: " ", with: "T")
        // "+00" → "+00:00"
        if let sign = value.lastIndex(where: { $0 == "+" || $0 == "-" }), value.distance(from: sign, to: value.endIndex) == 3 {
            value += ":00"
        }
        // Microseconds → milliseconds, which ISO8601DateFormatter reads.
        if let dot = value.firstIndex(of: "."),
            let zone = value[dot...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" })
        {
            let fraction = value[value.index(after: dot)..<zone].prefix(3)
            value =
                String(value[..<dot]) + "." + fraction.padding(toLength: 3, withPad: "0", startingAt: 0)
                + String(value[zone...])
        }
        return KeyedDate.parse(value)
    }
}
