import XCTest

/// Trimmed to the fields wisp reads, after the documented `GET /emails` answer.
private let emailList = """
    {"object":"list","has_more":false,"data":[
     {"id":"e2","to":["bounced@resend.dev"],"from":"wisp <onboarding@resend.dev>","created_at":"2026-12-02 00:08:13.577000+00",
      "subject":"wisp test","last_event":"bounced"},
     {"id":"e1","to":["delivered@resend.dev"],"created_at":"2026-12-02 00:08:13.43+00","subject":"wisp test","last_event":"delivered"},
     {"id":"e0","to":["a@example.com"],"created_at":"2026-12-01T10:00:00.000Z","subject":null,"last_event":"delivery_delayed"}
    ]}
    """

private func email(_ id: String, _ outcome: ResendEmail.Outcome, at created: Date) -> ResendEmail {
    ResendEmail(id: id, to: ["x@example.com"], subject: "s", created: created, outcome: outcome)
}

final class ResendParserTests: XCTestCase {
    func testEmailsReadRecipientSubjectTimeAndOutcome() throws {
        let page = try ResendParser.emails(Data(emailList.utf8))
        XCTAssertEqual(page.emails.map(\.outcome), [.bounced, .delivered, .sending])
        XCTAssertEqual(page.emails[0].to, ["bounced@resend.dev"])
        XCTAssertEqual(page.emails[0].created.timeIntervalSince1970, 1_796_170_093.577, accuracy: 0.001)
        XCTAssertEqual(page.emails[1].created.timeIntervalSince1970, 1_796_170_093.43, accuracy: 0.001)
        XCTAssertEqual(page.emails[2].subject, "")
    }

    func testOutcomes() {
        XCTAssertEqual(ResendEmail.Outcome(event: "opened"), .delivered)
        XCTAssertEqual(ResendEmail.Outcome(event: "suppressed"), .failed)
        XCTAssertEqual(ResendEmail.Outcome(event: "complained"), .complained)
        XCTAssertEqual(ResendEmail.Outcome(event: nil), .sending)
        XCTAssertTrue(ResendEmail.Outcome.failed.isBounce)
        XCTAssertFalse(ResendEmail.Outcome.complained.isBounce)
    }
}

final class ResendSummaryTests: XCTestCase {
    func testCountsTheLast24Hours() {
        let now = Date()
        let emails = [
            email("a", .delivered, at: now.addingTimeInterval(-60)),
            email("b", .bounced, at: now.addingTimeInterval(-120)),
            email("c", .delivered, at: now.addingTimeInterval(-25 * 3600)),
        ]
        let summary = ResendSummary(emails: emails, now: now)
        XCTAssertEqual(summary.sent, 2)
        XCTAssertEqual(summary.delivered, 1)
        XCTAssertEqual(summary.bounced, 1)
        XCTAssertEqual(summary.shown(.bounced).map(\.id), ["b"])
        XCTAssertEqual(summary.shown(.all).map(\.id), ["a", "b"])
    }
}

final class ResendWatchTests: XCTestCase {
    func testOldBouncesAreSeenAndNewOnesAreNewsUntilYouLook() {
        let now = Date()
        var watch = ResendWatch()
        let old = email("old", .bounced, at: now.addingTimeInterval(-600))
        XCTAssertEqual(watch.newBounces(in: [old]), [])
        let list = [email("new", .bounced, at: now), email("ok", .delivered, at: now), old]
        XCTAssertEqual(watch.newBounces(in: list).map(\.id), ["new"])
        watch.acknowledge(list)
        XCTAssertEqual(watch.newBounces(in: list), [])
    }

    func testAnEmailThatBouncesLaterIsNews() {
        let now = Date()
        var watch = ResendWatch()
        _ = watch.newBounces(in: [email("a", .sending, at: now)])
        XCTAssertEqual(watch.newBounces(in: [email("a", .bounced, at: now)]).map(\.id), ["a"])
    }
}

final class ResendClientTests: XCTestCase {
    func testFollowsPagesWhileTheyAreInTheWindowWithOnlyGets() async throws {
        let first = #"{"has_more":true,"data":[{"id":"b","to":["x"],"created_at":"2026-12-02T09:00:00Z","last_event":"delivered"}]}"#
        let second = #"{"has_more":true,"data":[{"id":"a","to":["x"],"created_at":"2026-11-30T09:00:00Z","last_event":"delivered"}]}"#
        let transport = KeyedFakeTransport(["/emails?limit=100": (200, first), "/emails?limit=100&after=b": (200, second)])
        let start = Date(timeIntervalSince1970: 1_796_202_000 - 24 * 3600)
        let emails = try await ResendClient(key: "re_x", transport: transport).emails(since: start)
        XCTAssertEqual(emails.map(\.id), ["b", "a"])
        XCTAssertEqual(transport.requests.count, 2, "stops once a page reaches past the window")
        XCTAssertTrue(transport.requests.allSatisfy { $0.method == "GET" && $0.headers["Authorization"] == "Bearer re_x" })
    }

    func testASendingOnlyKeyIsRejected() async {
        let transport = KeyedFakeTransport(["/emails?limit=1": (401, #"{"name":"restricted_api_key"}"#)])
        do {
            try await ResendClient(key: "re_send", transport: transport).check()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? KeyedServiceError, .rejected)
        }
    }
}
