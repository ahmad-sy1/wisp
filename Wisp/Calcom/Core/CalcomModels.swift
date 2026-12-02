import Foundation

/// One upcoming booking.
struct CalcomBooking: Identifiable, Equatable, Sendable {
    let id: String
    /// The event type's title, without Cal.com's "between host and attendee".
    let title: String
    let start: Date
    let end: Date
    /// The first attendee, or the host when you booked yourself.
    let with: String?
    /// A link to join, when the location is a video call.
    let videoURL: URL?
    /// "Cal Video", "Zoom", "Google Meet"…
    let place: String?

    var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
}

enum CalcomSchedule {
    /// The status shows from ten minutes before a booking until five minutes after it began.
    static let soonBefore: TimeInterval = 10 * 60
    static let soonAfter: TimeInterval = 5 * 60

    /// Bookings that haven't ended, soonest first.
    static func upcoming(_ bookings: [CalcomBooking], now: Date) -> [CalcomBooking] {
        bookings.filter { $0.end > now }.sorted { $0.start < $1.start }
    }

    /// The booking that starts within ten minutes, or began less than five minutes ago.
    static func soon(_ bookings: [CalcomBooking], now: Date) -> CalcomBooking? {
        upcoming(bookings, now: now).first {
            $0.start.timeIntervalSince(now) <= soonBefore && now.timeIntervalSince($0.start) < soonAfter
        }
    }

    /// When the closed notch must change next: a booking coming into its window, the
    /// minute changing while one shows, or it leaving the window. `nil` when nothing is due.
    static func nextChange(_ bookings: [CalcomBooking], now: Date) -> Date? {
        if let shown = soon(bookings, now: now) {
            // On the minute before the start, so *now* comes on time; after it, when it goes.
            let left = shown.start.timeIntervalSince(now)
            if left <= 0 { return shown.start.addingTimeInterval(soonAfter) }
            let step = left.truncatingRemainder(dividingBy: 60)
            return now.addingTimeInterval(step > 0 ? step : 60)
        }
        return upcoming(bookings, now: now).map { $0.start.addingTimeInterval(-soonBefore) }.filter { $0 > now }.min()
    }

    /// "10 min", "1 min", "now".
    static func countdown(to start: Date, now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        return minutes <= 0 ? String(localized: "now") : String(localized: "\(minutes) min")
    }

    /// "in 9 h 46 min", "in 5 min", "now".
    static func relative(to start: Date, now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return String(localized: "now") }
        if minutes < 60 { return String(localized: "in \(minutes) min") }
        if minutes < 24 * 60 { return String(localized: "in \(minutes / 60) h \(minutes % 60) min") }
        return String(localized: "in \(minutes / (24 * 60)) d")
    }
}

enum CalcomParser {
    private struct Wire: Decodable {
        struct Person: Decodable {
            let name: String?
        }
        struct Booking: Decodable {
            let id: Int?
            let uid: String?
            let title: String?
            let start: String
            let end: String
            let status: String?
            let meetingUrl: String?
            let location: String?
            let attendees: [Person]?
            let hosts: [Person]?
        }
        let data: [Booking]
    }

    private struct Me: Decodable {
        struct Data: Decodable {
            let name: String?
            let username: String?
        }
        let data: Data
    }

    static func bookings(_ data: Data) throws -> [CalcomBooking] {
        try JSONDecoder().decode(Wire.self, from: data).data.compactMap { booking in
            guard booking.status != "cancelled", booking.status != "rejected",
                let start = KeyedDate.parse(booking.start), let end = KeyedDate.parse(booking.end)
            else { return nil }
            let link = [booking.meetingUrl, booking.location].compactMap { $0 }.compactMap(videoLink).first
            return CalcomBooking(
                id: booking.uid ?? booking.id.map(String.init) ?? booking.start, title: title(booking.title ?? ""),
                start: start, end: end,
                with: booking.attendees?.first?.name ?? booking.hosts?.first?.name, videoURL: link,
                place: link.flatMap(place) ?? booking.location.flatMap { videoLink($0) == nil ? $0 : nil })
        }
    }

    static func name(_ data: Data) throws -> String {
        let me = try JSONDecoder().decode(Me.self, from: data).data
        return me.name ?? me.username ?? ""
    }

    /// "15 Minuten afspraak tussen Ahmad en Sam" → "15 Minuten afspraak".
    static func title(_ text: String) -> String {
        for joiner in [" between ", " tussen ", " zwischen ", " entre "] {
            // The last one: "Break between talks between Ahmad and Sam" keeps "Break between talks".
            if let range = text.range(of: joiner, options: .backwards) { return String(text[..<range.lowerBound]) }
        }
        return text
    }

    static func videoLink(_ text: String) -> URL? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
            url.host != nil
        else { return nil }
        return url
    }

    static func place(_ url: URL) -> String? {
        let host = url.host?.lowercased() ?? ""
        if host.hasSuffix("cal.com") && url.path.contains("/video") { return "Cal Video" }
        if host.contains("zoom.us") { return "Zoom" }
        if host == "meet.google.com" { return "Google Meet" }
        if host.contains("teams.microsoft") || host.contains("teams.live") { return "Teams" }
        if host.contains("whereby") { return "Whereby" }
        return nil
    }
}
