import XCTest

/// Trimmed to the fields wisp reads, after the documented `/v1/charges` answer.
private let chargeList = """
    {"object":"list","has_more":false,"data":[
     {"id":"ch_3","amount":2000,"amount_refunded":0,"currency":"usd","status":"failed","created":1796166198,
      "livemode":false,"failure_code":"card_declined","payment_method_details":{"card":{"brand":"visa","last4":"0002"}}},
     {"id":"ch_2","amount":2000,"amount_refunded":500,"currency":"usd","status":"succeeded","created":1796166193,
      "livemode":false,"failure_code":null,"payment_method_details":{"card":{"brand":"visa","last4":"4242"}}},
     {"id":"ch_1","amount":1500,"currency":"eur","status":"pending","created":1796166186}
    ]}
    """

private func charge(
    _ id: String, _ status: StripeCharge.Status, at created: Date, amount: Int = 2000, currency: String = "usd"
) -> StripeCharge {
    StripeCharge(
        id: id, amount: amount, amountRefunded: 0, currency: currency, status: status, created: created, brand: "visa",
        last4: "4242", failureCode: status == .failed ? "card_declined" : nil, isLive: false)
}

final class StripeParserTests: XCTestCase {
    func testChargesReadAmountStatusCardAndFailure() throws {
        let page = try StripeParser.charges(Data(chargeList.utf8))
        XCTAssertFalse(page.hasMore)
        XCTAssertEqual(page.charges.map(\.status), [.failed, .succeeded, .pending])
        XCTAssertEqual(page.charges[0].failureCode, "card_declined")
        XCTAssertEqual(page.charges[0].last4, "0002")
        XCTAssertEqual(page.charges[0].created, Date(timeIntervalSince1970: 1_796_166_198))
        XCTAssertEqual(page.charges[1].netAmount, 1500, "refunds come off")
        XCTAssertEqual(page.charges[0].netAmount, 0, "a failure is no revenue")
        XCTAssertEqual(page.charges[2].currency, "eur")
        XCTAssertNil(page.charges[2].brand)
    }

    func testKeyKinds() {
        XCTAssertEqual(StripeKeyKind("rk_test_abc"), .restrictedTest)
        XCTAssertEqual(StripeKeyKind("rk_live_abc"), .restrictedLive)
        XCTAssertEqual(StripeKeyKind("sk_live_abc"), .secret)
        XCTAssertEqual(StripeKeyKind("pk_test_abc"), .unknown)
        XCTAssertTrue(StripeKeyKind("rk_test_abc").isTestMode)
    }
}

final class StripeSummaryTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    func testTodayCountsSinceMidnightInTheMacsTimeZone() {
        // 2026-12-02 10:00 in Amsterdam; midnight there is 23:00 UTC the day before.
        let now = Date(timeIntervalSince1970: 1_796_202_000 + 3600)
        let charges = [
            charge("late", .succeeded, at: now.addingTimeInterval(-3600)),
            charge("failed", .failed, at: now.addingTimeInterval(-1800)),
            charge("yesterday", .succeeded, at: Date(timeIntervalSince1970: 1_796_166_000 - 60)),
        ]
        let today = StripeSummary(charges: charges, range: .today, now: now, calendar: calendar)
        XCTAssertEqual(today.revenue, 2000)
        XCTAssertEqual(today.succeeded, 1)
        XCTAssertEqual(today.failed, 1)
        XCTAssertEqual(today.recent.map(\.id), ["failed", "late"])
        let week = StripeSummary(charges: charges, range: .week, now: now, calendar: calendar)
        XCTAssertEqual(week.revenue, 4000)
    }

    func testRevenueIsInTheCurrencyMostChargesUse() {
        let now = Date()
        let charges = [
            charge("a", .succeeded, at: now.addingTimeInterval(-60), amount: 1000, currency: "eur"),
            charge("b", .succeeded, at: now.addingTimeInterval(-120), amount: 1000, currency: "eur"),
            charge("c", .succeeded, at: now.addingTimeInterval(-30), amount: 9900, currency: "usd"),
        ]
        let summary = StripeSummary(charges: charges, range: .today, now: now)
        XCTAssertEqual(summary.currency, "eur")
        XCTAssertEqual(summary.revenue, 2000)
        XCTAssertEqual(summary.succeeded, 3)
    }

    func testNothingYet() {
        let summary = StripeSummary(charges: [], range: .today, now: Date())
        XCTAssertNil(summary.currency)
        XCTAssertEqual(summary.revenue, 0)
        XCTAssertTrue(summary.recent.isEmpty)
    }
}

final class StripeWatchTests: XCTestCase {
    func testTheFirstAnswerIsSeenSoOldFailuresNeverShow() {
        var watch = StripeWatch()
        let now = Date()
        let old = charge("old", .failed, at: now.addingTimeInterval(-60))
        XCTAssertEqual(watch.news(in: [old]), [])
        let new = charge("new", .failed, at: now)
        XCTAssertEqual(watch.news(in: [new, old]).map(\.id), ["new"])
    }

    func testLookingClearsTheNews() {
        let now = Date()
        var watch = StripeWatch(seen: [])
        let list = [charge("a", .succeeded, at: now)]
        XCTAssertEqual(watch.news(in: list).count, 1)
        watch.acknowledge(list)
        XCTAssertEqual(watch.news(in: list), [])
    }

    func testAPendingChargeThatFailsLaterIsNews() {
        let now = Date()
        var watch = StripeWatch()
        _ = watch.news(in: [charge("sepa", .pending, at: now.addingTimeInterval(-3600))])
        watch.acknowledge([charge("sepa", .pending, at: now.addingTimeInterval(-3600))])
        XCTAssertEqual(watch.news(in: [charge("sepa", .failed, at: now.addingTimeInterval(-3600))]).map(\.id), ["sepa"])
    }

    func testTwoChargesInTheSameSecondAreBothNews() {
        let now = Date(timeIntervalSince1970: 1_796_166_198)
        var watch = StripeWatch()
        let first = charge("a", .succeeded, at: now)
        _ = watch.news(in: [first])
        XCTAssertEqual(watch.news(in: [charge("b", .failed, at: now), first]).map(\.id), ["b"])
    }

    func testForgetsWhatLeftTheWindow() {
        let now = Date()
        var watch = StripeWatch(seen: ["gone"])
        watch.acknowledge([charge("a", .succeeded, at: now)])
        XCTAssertEqual(watch.seen, ["a"])
    }

    func testCompactsFollowTheSwitches() {
        let now = Date()
        let news = [
            charge("f", .failed, at: now, amount: 2000),
            charge("s1", .succeeded, at: now.addingTimeInterval(-1), amount: 2000),
            charge("s2", .succeeded, at: now.addingTimeInterval(-2), amount: 1000),
        ]
        XCTAssertEqual(
            StripeWatch.compacts(news: news, failures: true, payments: false), [.failed(amount: 2000, currency: "usd")])
        XCTAssertEqual(
            StripeWatch.compacts(news: news, failures: true, payments: true),
            [.failed(amount: 2000, currency: "usd"), .received(amount: 3000, currency: "usd")])
        XCTAssertEqual(StripeWatch.compacts(news: news, failures: false, payments: false), [])
    }
}

final class StripeMoneyTests: XCTestCase {
    private let english = Locale(identifier: "en_US")

    func testFormatsMinorUnits() {
        XCTAssertEqual(StripeMoney.format(4000, currency: "usd", locale: english), "$40.00")
        XCTAssertEqual(StripeMoney.format(500, currency: "jpy", locale: english), "¥500")
    }

    func testShortDropsRoundCents() {
        XCTAssertEqual(StripeMoney.short(2000, currency: "usd", locale: english), "+$20")
        XCTAssertEqual(StripeMoney.short(2050, currency: "usd", locale: english), "+$20.50")
    }
}

final class StripeClientTests: XCTestCase {
    func testChargesSinceAStartFollowPagesWithOnlyGets() async throws {
        let start = Date(timeIntervalSince1970: 1_796_000_000)
        let first = #"{"has_more":true,"data":[{"id":"ch_b","amount":100,"currency":"usd","status":"succeeded","created":1796100000}]}"#
        let second = #"{"has_more":false,"data":[{"id":"ch_a","amount":100,"currency":"usd","status":"failed","created":1796090000}]}"#
        let transport = KeyedFakeTransport([
            "/v1/charges?limit=100&created%5Bgte%5D=1796000000": (200, first),
            "/v1/charges?limit=100&created%5Bgte%5D=1796000000&starting_after=ch_b": (200, second),
        ])
        let list = try await StripeClient(key: "rk_test_x", transport: transport).charges(since: start)
        XCTAssertEqual(list.charges.map(\.id), ["ch_b", "ch_a"])
        XCTAssertTrue(list.isComplete)
        XCTAssertTrue(transport.requests.allSatisfy { $0.method == "GET" && $0.body == nil })
        XCTAssertTrue(transport.requests.allSatisfy { $0.headers["Authorization"] == "Bearer rk_test_x" })
    }

    func testARefusedKeyIsRejected() async {
        let transport = KeyedFakeTransport(["/v1/charges?limit=1": (401, #"{"error":{"type":"invalid_request_error"}}"#)])
        do {
            try await StripeClient(key: "rk_test_old", transport: transport).check()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? KeyedServiceError, .rejected)
        }
    }
}

final class StripeHomeTileTests: XCTestCase {
    func testShowingTheTileOnAFullHomeTakesTheLastPlace() {
        let full = HomeLayout(items: [.inProgress, .github, .music, .nextEvent])
        XCTAssertEqual(full.setting(.stripe, shown: true).items, [.inProgress, .github, .music, .stripe])
        XCTAssertEqual(full.setting(.stripe, shown: true).setting(.stripe, shown: false).items, [.inProgress, .github, .music])
    }
}
