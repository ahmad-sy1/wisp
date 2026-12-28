import Foundation

/// One charge: a payment attempt, whether it went through or not.
struct StripeCharge: Identifiable, Equatable, Sendable {
    enum Status: String, Sendable {
        case succeeded, failed, pending
    }

    let id: String
    /// In the currency's smallest unit (cents).
    let amount: Int
    let amountRefunded: Int
    /// Lower case ISO code, as Stripe sends it ("usd").
    let currency: String
    let status: Status
    let created: Date
    let brand: String?
    let last4: String?
    let failureCode: String?
    let isLive: Bool

    /// What counts as revenue: what went through, minus what was refunded.
    var netAmount: Int { status == .succeeded ? max(amount - amountRefunded, 0) : 0 }
}

/// Today or the last seven days (the switch in board 17).
enum StripeRange: String, CaseIterable, Sendable {
    case today, week

    func start(now: Date, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: now)
        switch self {
        case .today: return midnight
        case .week: return calendar.date(byAdding: .day, value: -6, to: midnight) ?? midnight
        }
    }
}

/// What the tab, the Home tile and Settings show for a range.
struct StripeSummary: Equatable, Sendable {
    /// The currency most charges in the range use; revenue in other currencies isn't added in.
    let currency: String?
    let revenue: Int
    let succeeded: Int
    let failed: Int
    /// Newest first.
    let recent: [StripeCharge]

    init(charges: [StripeCharge], range: StripeRange, now: Date, calendar: Calendar = .current) {
        let start = range.start(now: now, calendar: calendar)
        let inRange = charges.filter { $0.created >= start && $0.created <= now.addingTimeInterval(60) }
            .sorted { $0.created > $1.created }
        let counts = Dictionary(grouping: inRange.filter { $0.status == .succeeded }, by: \.currency).mapValues(\.count)
        // Most charges first, then the newest charge's currency, so the choice is stable.
        let main =
            counts.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }?.key ?? inRange.first?.currency
        currency = main
        revenue = inRange.filter { $0.currency == main }.reduce(0) { $0 + $1.netAmount }
        succeeded = inRange.filter { $0.status == .succeeded }.count
        failed = inRange.filter { $0.status == .failed }.count
        recent = inRange
    }
}

/// What may show on the closed notch (board 22).
enum StripeCompact: Equatable, Sendable {
    /// A payment failed since you last looked: urgent.
    case failed(amount: Int, currency: String)
    /// Money came in since you last looked: calm, off by default.
    case received(amount: Int, currency: String)
}

/// Which charges are new since you looked at the tab: settled (succeeded or failed) and not
/// seen yet. A pending charge that settles later is news then. The first answer after
/// connecting counts as seen, so an old failure never shows up as news.
struct StripeWatch: Equatable, Sendable {
    /// IDs of settled charges you've seen; `nil` until the first answer.
    var seen: Set<String>?

    private static func settled(_ charges: [StripeCharge]) -> [StripeCharge] {
        charges.filter { $0.status != .pending }
    }

    /// Settled charges not seen yet, newest first. The first call only marks what's there.
    mutating func news(in charges: [StripeCharge]) -> [StripeCharge] {
        guard let seen else {
            self.seen = Set(Self.settled(charges).map(\.id))
            return []
        }
        return Self.settled(charges).filter { !seen.contains($0.id) }.sorted { $0.created > $1.created }
    }

    /// You looked: everything settled in `charges` is seen. IDs that left the window are forgotten.
    mutating func acknowledge(_ charges: [StripeCharge]) {
        let current = Set(charges.map(\.id))
        seen = (seen ?? []).intersection(current).union(Self.settled(charges).map(\.id))
    }

    /// What the closed notch shows: the newest failure, and what came in, each when switched on.
    static func compacts(news: [StripeCharge], failures: Bool, payments: Bool) -> [StripeCompact] {
        var result: [StripeCompact] = []
        if failures, let failed = news.first(where: { $0.status == .failed }) {
            result.append(.failed(amount: failed.amount, currency: failed.currency))
        }
        if payments, let first = news.first(where: { $0.status == .succeeded }) {
            let total = news.filter { $0.status == .succeeded && $0.currency == first.currency }.reduce(0) { $0 + $1.netAmount }
            if total > 0 { result.append(.received(amount: total, currency: first.currency)) }
        }
        return result
    }
}

enum StripeMoney {
    /// Currencies without minor units (Stripe's list).
    private static let zeroDecimal: Set<String> = [
        "bif", "clp", "djf", "gnf", "jpy", "kmf", "krw", "mga", "pyg", "rwf", "ugx", "vnd", "vuv", "xaf", "xof", "xpf",
    ]

    static func decimal(_ amount: Int, currency: String) -> Decimal {
        zeroDecimal.contains(currency.lowercased()) ? Decimal(amount) : Decimal(amount) / 100
    }

    /// "$40.00" (or "US$ 40,00" in Dutch).
    static func format(_ amount: Int, currency: String, locale: Locale = .current) -> String {
        decimal(amount, currency: currency).formatted(.currency(code: currency.uppercased()).locale(locale))
    }

    /// "+$20": a round amount without its cents, for the closed notch.
    static func short(_ amount: Int, currency: String, locale: Locale = .current) -> String {
        let value = decimal(amount, currency: currency)
        var style = Decimal.FormatStyle.Currency(code: currency.uppercased()).locale(locale)
        if value == value.rounded() { style = style.precision(.fractionLength(0)) }
        return "+" + value.formatted(style)
    }
}

extension Decimal {
    fileprivate func rounded() -> Decimal {
        var copy = self
        var result = Decimal()
        NSDecimalRound(&result, &copy, 0, .plain)
        return result
    }
}

enum StripeKeyKind: Equatable, Sendable {
    case restrictedTest, restrictedLive
    /// A secret key can change and refund things; wisp only takes restricted keys.
    case secret
    case unknown

    init(_ key: String) {
        if key.hasPrefix("rk_test_") {
            self = .restrictedTest
        } else if key.hasPrefix("rk_live_") {
            self = .restrictedLive
        } else if key.hasPrefix("sk_") {
            self = .secret
        } else {
            self = .unknown
        }
    }

    var isTestMode: Bool { self == .restrictedTest }
}

enum StripeParser {
    struct Page: Sendable {
        let charges: [StripeCharge]
        let hasMore: Bool
    }

    private struct Wire: Decodable {
        struct Charge: Decodable {
            struct Details: Decodable {
                struct Card: Decodable {
                    let brand: String?
                    let last4: String?
                }
                let card: Card?
            }
            let id: String
            let amount: Int
            let amount_refunded: Int?
            let currency: String
            let status: String
            let created: TimeInterval
            let livemode: Bool?
            let failure_code: String?
            let payment_method_details: Details?
        }
        let data: [Charge]
        let has_more: Bool?
    }

    static func charges(_ data: Data) throws -> Page {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        let charges = wire.data.map { charge in
            StripeCharge(
                id: charge.id, amount: charge.amount, amountRefunded: charge.amount_refunded ?? 0,
                currency: charge.currency.lowercased(), status: StripeCharge.Status(rawValue: charge.status) ?? .pending,
                created: Date(timeIntervalSince1970: charge.created), brand: charge.payment_method_details?.card?.brand,
                last4: charge.payment_method_details?.card?.last4, failureCode: charge.failure_code,
                isLive: charge.livemode ?? false)
        }
        return Page(charges: charges, hasMore: wire.has_more ?? false)
    }
}
