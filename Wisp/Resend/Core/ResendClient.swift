import Foundation

/// Resend's REST API with an API key. Only GET requests: wisp never sends mail.
struct ResendClient: Sendable {
    let key: String
    let transport: HTTPTransport

    private static let base = "https://api.resend.com"
    static let maxPages = 3

    private var requester: KeyedRequester {
        KeyedRequester(headers: ["Authorization": "Bearer \(key)"], transport: transport)
    }

    /// One email, to see that the key may read (a sending-only key is refused with 401).
    func check() async throws {
        _ = try ResendParser.emails(try await requester.get(url("/emails?limit=1")))
    }

    /// The emails of the last 24 hours, newest first, up to `maxPages` pages of 100.
    func emails(since start: Date) async throws -> [ResendEmail] {
        var all: [ResendEmail] = []
        var after: String?
        for _ in 0..<Self.maxPages {
            var path = "/emails?limit=100"
            if let after { path += "&after=\(after)" }
            let page = try ResendParser.emails(try await requester.get(url(path)))
            all += page.emails
            // Newest first: once a page reaches past the window, the rest is older.
            guard page.hasMore, let last = page.emails.last, last.created >= start else { break }
            after = last.id
        }
        return all
    }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: Self.base + path) else { throw KeyedServiceError.unreachable }
        return url
    }
}

enum ResendLinks {
    static let apiKeys = "https://resend.com/api-keys"
    static let emails = URL(string: "https://resend.com/emails")!
}
