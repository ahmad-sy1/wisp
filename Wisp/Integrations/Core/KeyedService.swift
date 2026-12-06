import Foundation

// What Stripe, Resend, Cal.com, Notion and n8n have in common: one key from the Keychain,
// read-only GET requests, and a check every few minutes only when something needs it.

/// How a keyed service answered.
enum KeyedServiceError: Error, Equatable, Sendable {
    /// The key was refused (401, 403).
    case rejected
    case unreachable
}

/// Where a keyed service stands.
enum KeyedServiceStatus: Equatable, Sendable {
    case notConnected
    case connecting
    case connected
    /// The service stopped accepting the stored key.
    case rejected(since: Date)

    var hasKey: Bool { self != .notConnected }
}

/// One read-only request with a key. Every keyed service goes through here, so none of them
/// can send anything but a GET (or Notion's search, which only reads).
struct KeyedRequester: Sendable {
    let headers: [String: String]
    let transport: HTTPTransport

    func get(_ url: URL) async throws -> Data {
        try await send(HTTPRequest(url: url, method: "GET", headers: headers.merging(["Accept": "application/json"]) { a, _ in a }))
    }

    /// A POST that only reads (Notion's `/v1/search`). Never used to change anything.
    func search(_ url: URL, body: Data) async throws -> Data {
        var headers = headers
        headers["Accept"] = "application/json"
        headers["Content-Type"] = "application/json"
        return try await send(HTTPRequest(url: url, method: "POST", headers: headers, body: body))
    }

    private func send(_ request: HTTPRequest) async throws -> Data {
        let response: HTTPResponse
        do {
            response = try await transport.send(request)
        } catch {
            throw KeyedServiceError.unreachable
        }
        switch response.status {
        case 200..<300: return response.body
        case 401, 403: throw KeyedServiceError.rejected
        default: throw KeyedServiceError.unreachable
        }
    }
}

/// When to ask a keyed service again. Nothing runs while the Mac or its screen sleeps, and
/// nothing runs in the background unless a closed-notch status is switched on: with the notch
/// closed and those off, a keyed service costs 0 % CPU.
struct KeyedPollPlan: Equatable, Sendable {
    /// While its tab or Home tile is on screen.
    static let visibleInterval: TimeInterval = 60
    /// With the notch closed, for a closed-notch status (board 23: every 5 minutes).
    static let backgroundInterval: TimeInterval = 300
    /// Opening the tab again soon after a check doesn't ask again.
    static let freshFor: TimeInterval = 20

    var hasKey = false
    var isVisible = false
    var wantsBackground = false
    var asleep = false

    /// Seconds until the next check; `nil` asks nothing.
    var interval: TimeInterval? {
        guard hasKey, !asleep else { return nil }
        if isVisible { return Self.visibleInterval }
        return wantsBackground ? Self.backgroundInterval : nil
    }

    /// Ask now: on screen (or wanted in the background) and the last answer isn't fresh.
    func shouldAskNow(lastAsked: Date?, now: Date) -> Bool {
        guard interval != nil else { return false }
        guard let lastAsked else { return true }
        return now.timeIntervalSince(lastAsked) >= Self.freshFor
    }
}

enum KeyedDate {
    /// ISO 8601 with or without fractional seconds ("2026-12-02T09:00:00.000Z").
    // ISO8601DateFormatter is thread-safe; made once, not per date.
    nonisolated(unsafe) private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    nonisolated(unsafe) private static let whole = ISO8601DateFormatter()

    static func parse(_ text: String?) -> Date? {
        guard let text else { return nil }
        return fractional.date(from: text) ?? whole.date(from: text)
    }

    /// Midnight today in `calendar`'s time zone.
    static func startOfDay(_ now: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: now)
    }
}

extension HomeLayout {
    /// *Show tile on Home* in an integration's settings: on adds the tile at the end (taking
    /// the last place when Home is full), off takes it away.
    func setting(_ item: HomeItem, shown: Bool) -> HomeLayout {
        if shown {
            guard !items.contains(item) else { return self }
            return HomeLayout(items: items.count < 4 ? items + [item] : Array(items.prefix(3)) + [item])
        }
        // Empty falls back to *In progress* (HomeLayout's own rule).
        return HomeLayout(items: items.filter { $0 != item })
    }
}
