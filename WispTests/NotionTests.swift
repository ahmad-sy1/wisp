import XCTest

/// Trimmed to the fields wisp reads, after the documented `POST /v1/search` answer.
private let searchAnswer = """
    {"object":"list","has_more":false,"next_cursor":null,"results":[
     {"object":"page","id":"p1","last_edited_time":"2026-12-02T09:19:00.000Z","last_edited_by":{"object":"user","id":"u1"},
      "parent":{"type":"workspace","workspace":true},"url":"https://app.notion.com/p/p1","in_trash":false,
      "properties":{"Name":{"id":"title","type":"title","title":[{"plain_text":"wisp – "},{"plain_text":"integraties test"}]}}},
     {"object":"page","id":"p2","last_edited_time":"2026-12-01T08:00:00.000Z","parent":{"type":"database_id"},
      "properties":{"title":{"type":"title","title":[]}}},
     {"object":"page","id":"p3","last_edited_time":"2026-12-02T08:00:00.000Z","in_trash":true,"properties":{}},
     {"object":"database","id":"d1","last_edited_time":"2026-12-02T08:00:00.000Z"}
    ]}
    """

final class NotionParserTests: XCTestCase {
    func testSearchReadsTitleEditorParentAndSkipsTrash() throws {
        let page = try NotionParser.search(Data(searchAnswer.utf8))
        XCTAssertNil(page.nextCursor)
        XCTAssertEqual(page.pages.map(\.id), ["p1", "p2"])
        XCTAssertEqual(page.pages[0].title, "wisp – integraties test")
        XCTAssertEqual(page.pages[0].editedBy, "u1")
        XCTAssertEqual(page.pages[0].parent, .workspace)
        XCTAssertEqual(page.pages[1].title, "")
        XCTAssertEqual(page.pages[1].parent, .database)
    }

    func testTodayIsSinceMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let pages = try NotionParser.search(Data(searchAnswer.utf8)).pages
        let now = Date(timeIntervalSince1970: 1_796_202_000 + 3600)  // 2026-12-02 11:00 in Amsterdam
        XCTAssertEqual(NotionToday.edited(pages, now: now, calendar: calendar).map(\.id), ["p1"])
    }
}

final class NotionClientTests: XCTestCase {
    func testSearchOnlyReadsAndUsesTheVersionHeader() async throws {
        let transport = KeyedFakeTransport(["/v1/search": (200, searchAnswer)])
        let (pages, isCut) = try await NotionClient(key: "ntn_x", transport: transport).pages(editedSince: .distantPast)
        XCTAssertFalse(isCut)
        XCTAssertEqual(pages.count, 2)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.method, "POST", "Notion's search is a POST that only reads")
        XCTAssertEqual(request.headers["Notion-Version"], "2022-06-28")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: Any])
        XCTAssertEqual((body["filter"] as? [String: String])?["value"], "page")
        XCTAssertEqual((body["sort"] as? [String: String])?["timestamp"], "last_edited_time")
    }

    /// The fake gives every search the same answer: one page edited on 2 December, and more to come.
    func testStopsAtThePageLimitOrAtTheStart() async throws {
        let more = searchAnswer.replacingOccurrences(
            of: #""has_more":false,"next_cursor":null"#, with: #""has_more":true,"next_cursor":"c2""#)
        let endless = KeyedFakeTransport(["/v1/search": (200, more)])
        let all = try await NotionClient(key: "k", transport: endless).pages(editedSince: .distantPast)
        XCTAssertTrue(all.isCut)
        XCTAssertEqual(endless.requests.count, NotionClient.maxPages)
        let second = try XCTUnwrap(JSONSerialization.jsonObject(with: endless.requests[1].body ?? Data()) as? [String: Any])
        XCTAssertEqual(second["start_cursor"] as? String, "c2")

        let today = KeyedFakeTransport(["/v1/search": (200, more)])
        let recent = try await NotionClient(key: "k", transport: today).pages(editedSince: .distantFuture)
        XCTAssertFalse(recent.isCut)
        XCTAssertEqual(today.requests.count, 1, "stops once a page reaches before the start")
    }

    func testARefusedSecretIsRejectedButAMissingUserIsNot() async {
        let transport = KeyedFakeTransport(["/v1/users/me": (401, "{}"), "/v1/users/u1": (403, "{}")])
        let client = NotionClient(key: "ntn_old", transport: transport)
        do {
            _ = try await client.workspace()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? KeyedServiceError, .rejected)
        }
        let name = await client.userName("u1")
        XCTAssertNil(name, "no user-information capability: no name, no error")
    }
}
