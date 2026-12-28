import Foundation

/// Stripe's REST API with a restricted key. Only GET requests: wisp never creates, changes
/// or refunds anything.
struct StripeClient: Sendable {
    let key: String
    let transport: HTTPTransport

    private static let base = "https://api.stripe.com/v1"
    /// A busy account's week stops here (500 charges); `ChargeList.isComplete` says so.
    static let maxPages = 5

    struct ChargeList: Sendable {
        let charges: [StripeCharge]
        /// False when Stripe had more than `maxPages` pages: totals are then a lower bound.
        let isComplete: Bool
    }

    private var requester: KeyedRequester {
        // Stripe takes the key as the user name of basic auth, or as a bearer token.
        KeyedRequester(headers: ["Authorization": "Bearer \(key)"], transport: transport)
    }

    /// One charge, to see that the key works and may read charges.
    func check() async throws {
        _ = try StripeParser.charges(try await requester.get(url("/charges?limit=1")))
    }

    /// Every charge since `start`, newest first, up to `maxPages` pages.
    func charges(since start: Date) async throws -> ChargeList {
        var all: [StripeCharge] = []
        var after: String?
        for _ in 0..<Self.maxPages {
            var path = "/charges?limit=100&created%5Bgte%5D=\(Int(start.timeIntervalSince1970))"
            if let after { path += "&starting_after=\(after)" }
            let page = try StripeParser.charges(try await requester.get(url(path)))
            all += page.charges
            guard page.hasMore, let last = page.charges.last else { return ChargeList(charges: all, isComplete: true) }
            after = last.id
        }
        return ChargeList(charges: all, isComplete: false)
    }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: Self.base + path) else { throw KeyedServiceError.unreachable }
        return url
    }
}

enum StripeLinks {
    static let apiKeys = "https://dashboard.stripe.com/apikeys"
    static func payments(testMode: Bool) -> URL {
        URL(string: testMode ? "https://dashboard.stripe.com/test/payments" : "https://dashboard.stripe.com/payments")!
    }
}
