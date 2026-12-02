import XCTest

/// Answers by path and query, and remembers what was asked. Shared by the keyed services' tests.
final class KeyedFakeTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: (Int, String)]
    private(set) var requests: [HTTPRequest] = []

    init(_ answers: [String: (Int, String)]) { self.answers = answers }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let key = request.url.path + (request.url.query.map { "?" + $0 } ?? "")
        let answer = lock.withLock {
            requests.append(request)
            return answers[key] ?? (404, "{}")
        }
        return HTTPResponse(status: answer.0, headers: [:], body: Data(answer.1.utf8))
    }
}

final class KeyedRequesterTests: XCTestCase {
    private let url = URL(string: "https://example.com/v1/things")!

    func testStatusesMapToRejectedAndUnreachable() async {
        for (status, expected) in [(401, KeyedServiceError.rejected), (403, .rejected), (500, .unreachable), (404, .unreachable)] {
            let requester = KeyedRequester(headers: [:], transport: KeyedFakeTransport(["/v1/things": (status, "{}")]))
            do {
                _ = try await requester.get(url)
                XCTFail("\(status) must throw")
            } catch {
                XCTAssertEqual(error as? KeyedServiceError, expected, "\(status)")
            }
        }
    }

    func testGetSendsOnlyAGetWithTheKey() async throws {
        let transport = KeyedFakeTransport(["/v1/things": (200, "{}")])
        _ = try await KeyedRequester(headers: ["Authorization": "Bearer k"], transport: transport).get(url)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertNil(request.body)
        XCTAssertEqual(request.headers["Authorization"], "Bearer k")
        XCTAssertEqual(request.headers["Accept"], "application/json")
    }
}

final class KeyedPollPlanTests: XCTestCase {
    func testNothingRunsWithoutAKeyOrWhileAsleep() {
        XCTAssertNil(KeyedPollPlan(hasKey: false, isVisible: true, wantsBackground: true).interval)
        XCTAssertNil(KeyedPollPlan(hasKey: true, isVisible: true, wantsBackground: true, asleep: true).interval)
    }

    func testClosedNotchWithStatusesOffCostsNothing() {
        XCTAssertNil(KeyedPollPlan(hasKey: true, isVisible: false, wantsBackground: false).interval)
    }

    func testOnScreenEveryMinuteInTheBackgroundEveryFiveMinutes() {
        XCTAssertEqual(KeyedPollPlan(hasKey: true, isVisible: true).interval, 60)
        XCTAssertEqual(KeyedPollPlan(hasKey: true, wantsBackground: true).interval, 300)
    }

    func testOpeningAgainSoonAfterAnAnswerDoesntAskAgain() {
        let plan = KeyedPollPlan(hasKey: true, isVisible: true)
        let now = Date()
        XCTAssertTrue(plan.shouldAskNow(lastAsked: nil, now: now))
        XCTAssertFalse(plan.shouldAskNow(lastAsked: now.addingTimeInterval(-5), now: now))
        XCTAssertTrue(plan.shouldAskNow(lastAsked: now.addingTimeInterval(-30), now: now))
        XCTAssertFalse(KeyedPollPlan(hasKey: true).shouldAskNow(lastAsked: nil, now: now))
    }
}

final class KeyedDateTests: XCTestCase {
    func testReadsWithAndWithoutFractions() {
        XCTAssertEqual(KeyedDate.parse("2026-12-02T09:00:00.000Z"), Date(timeIntervalSince1970: 1_796_202_000))
        XCTAssertEqual(KeyedDate.parse("2026-12-02T09:00:00Z"), Date(timeIntervalSince1970: 1_796_202_000))
        XCTAssertNil(KeyedDate.parse("yesterday"))
        XCTAssertNil(KeyedDate.parse(nil))
    }
}

final class HomeTileSettingTests: XCTestCase {
    func testShowingATileAddsItOnceAndHidingTakesItAway() {
        let three = HomeLayout(items: [.inProgress, .github, .music])
        XCTAssertEqual(three.setting(.nextEvent, shown: true).items, [.inProgress, .github, .music, .nextEvent])
        let full = HomeLayout(items: [.inProgress, .github, .music, .nextEvent])
        XCTAssertEqual(full.setting(.github, shown: true), full)
        let replaced = HomeLayout(items: [.inProgress, .github, .music, .nextEvent]).setting(.inProgress, shown: false)
        XCTAssertEqual(replaced.items, [.github, .music, .nextEvent])
    }

    func testHidingTheOnlyTileFallsBackToInProgress() {
        XCTAssertEqual(HomeLayout(items: [.music]).setting(.music, shown: false).items, [.inProgress])
    }
}
