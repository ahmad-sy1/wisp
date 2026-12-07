import Foundation

/// Cal.com's API v2 with an API key. Only GET requests: wisp never books, moves or cancels.
struct CalcomClient: Sendable {
    let key: String
    let transport: HTTPTransport

    private static let base = "https://api.cal.com/v2"

    private var requester: KeyedRequester {
        KeyedRequester(
            headers: ["Authorization": "Bearer \(key)", "cal-api-version": "2024-08-13"], transport: transport)
    }

    /// Who the key belongs to; also checks that it works.
    func name() async throws -> String {
        try CalcomParser.name(try await requester.get(url("/me")))
    }

    /// The next bookings, soonest first.
    func upcoming() async throws -> [CalcomBooking] {
        try CalcomParser.bookings(try await requester.get(url("/bookings?status=upcoming&take=10&sortStart=asc")))
            .sorted { $0.start < $1.start }
    }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: Self.base + path) else { throw KeyedServiceError.unreachable }
        return url
    }
}

enum CalcomLinks {
    static let apiKeys = "https://app.cal.com/settings/developer/api-keys"
    static let bookings = URL(string: "https://app.cal.com/bookings/upcoming")!
}
