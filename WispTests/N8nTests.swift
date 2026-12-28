import XCTest

/// Trimmed to the fields wisp reads, after n8n's public API (`/api/v1`).
private let workflowList = """
    {"data":[{"id":"w1","name":"My workflow","active":false},{"id":"w2","name":"My workflow 2","active":true},
     {"id":"w3","name":"Old","active":false,"isArchived":true}],"nextCursor":null}
    """
private let executionList = """
    {"data":[
     {"id":"2","finished":false,"mode":"manual","status":"error","startedAt":"2026-12-02T09:30:49.517Z","workflowId":"w2"},
     {"id":"1","finished":true,"mode":"manual","status":"success","startedAt":"2026-12-02T09:30:24.167Z","workflowId":"w1"},
     {"id":"0","finished":true,"mode":"trigger","status":"crashed","startedAt":"2026-12-01T08:00:00.000Z","workflowId":"w1"}
    ],"nextCursor":null}
    """
private let failedRun = """
    {"id":"2","status":"error","data":{"resultData":{"error":{"message":"test fout [line 1]"},"lastNodeExecuted":"Fout"}}}
    """

final class N8nParserTests: XCTestCase {
    func testWorkflowsSkipArchived() throws {
        XCTAssertEqual(try N8nParser.workflows(Data(workflowList.utf8)).map(\.id), ["w1", "w2"])
    }

    func testExecutionsAndFailure() throws {
        let runs = try N8nParser.executions(Data(executionList.utf8))
        XCTAssertEqual(runs.map(\.status), [.failed, .success, .failed], "crashed counts as failed")
        XCTAssertEqual(runs[1].mode, "manual")
        let failure = try XCTUnwrap(try N8nParser.failure(Data(failedRun.utf8)))
        XCTAssertEqual(failure, N8nFailure(node: "Fout", message: "test fout"))
        XCTAssertEqual(N8nWords.detail(runs[0], failure: failure), "Error in Fout: test fout")
    }

    func testServerAddresses() {
        XCTAssertEqual(N8nServer.normalized("localhost:5678")?.absoluteString, "http://localhost:5678")
        XCTAssertEqual(N8nServer.normalized("https://n8n.example.com/api/v1/")?.absoluteString, "https://n8n.example.com")
        XCTAssertNil(N8nServer.normalized("ftp://x"))
        XCTAssertEqual(N8nServer.label(URL(string: "http://localhost:5678")!), "localhost:5678")
    }
}

final class N8nSummaryTests: XCTestCase {
    func testTodayAndRowsByLastRun() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let now = Date(timeIntervalSince1970: 1_796_202_000 + 3 * 3600)  // 2026-12-02 13:00 in Amsterdam
        let summary = N8nSummary(
            workflows: try N8nParser.workflows(Data(workflowList.utf8)),
            executions: try N8nParser.executions(Data(executionList.utf8)), now: now, calendar: calendar)
        XCTAssertEqual(summary.runs, 2)
        XCTAssertEqual(summary.failed, 1)
        XCTAssertEqual(summary.rows.map(\.id), ["w2", "w1"])
        XCTAssertEqual(summary.rows[1].last.id, "1", "the newest run of each workflow")
    }

    func testWatchSeesOldFailuresAndTellsNewOnes() throws {
        let runs = try N8nParser.executions(Data(executionList.utf8))
        var watch = N8nWatch()
        XCTAssertEqual(watch.newFailures(in: runs), [])
        let new = N8nExecution(id: "3", workflowID: "w1", status: .failed, mode: "trigger", started: Date())
        XCTAssertEqual(watch.newFailures(in: [new] + runs).map(\.id), ["3"])
        watch.acknowledge([new] + runs)
        XCTAssertEqual(watch.newFailures(in: [new] + runs), [])
    }
}

final class N8nClientTests: XCTestCase {
    func testOnlyGetsWithTheKeyHeaderOnTheServer() async throws {
        let transport = KeyedFakeTransport([
            "/api/v1/workflows?limit=100": (200, workflowList), "/api/v1/executions?limit=100": (200, executionList),
            "/api/v1/executions/2?includeData=true": (200, failedRun),
        ])
        let client = N8nClient(server: URL(string: "http://localhost:5678")!, key: "n8n_x", transport: transport)
        let flows = try await client.workflows()
        let runs = try await client.executions().runs
        let failure = try await client.failure(of: runs[0])
        XCTAssertEqual(flows.count, 2)
        XCTAssertEqual(failure?.node, "Fout")
        XCTAssertTrue(transport.requests.allSatisfy { $0.method == "GET" && $0.headers["X-N8N-API-KEY"] == "n8n_x" })
        XCTAssertTrue(transport.requests.allSatisfy { $0.url.host == "localhost" && $0.url.port == 5678 })
    }

    func testARefusedKeyIsRejected() async {
        let transport = KeyedFakeTransport(["/api/v1/workflows?limit=100": (401, #"{"message":"unauthorized"}"#)])
        do {
            _ = try await N8nClient(server: URL(string: "http://localhost:5678")!, key: "old", transport: transport).workflows()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? KeyedServiceError, .rejected)
        }
    }
}

final class N8nPagingTests: XCTestCase {
    func testFollowsTheCursorBackToMidnight() async throws {
        let first = #"{"data":[{"id":"9","status":"success","startedAt":"2026-12-02T12:00:00Z","workflowId":"w1"}],"nextCursor":"c2"}"#
        let second = #"{"data":[{"id":"8","status":"error","startedAt":"2026-12-01T12:00:00Z","workflowId":"w1"}],"nextCursor":"c3"}"#
        let transport = KeyedFakeTransport([
            "/api/v1/executions?limit=100": (200, first), "/api/v1/executions?limit=100&cursor=c2": (200, second),
        ])
        let client = N8nClient(server: URL(string: "http://localhost:5678")!, key: "k", transport: transport)
        let (runs, isCut) = try await client.executions(since: Date(timeIntervalSince1970: 1_796_166_000))
        XCTAssertFalse(isCut)
        XCTAssertEqual(runs.map(\.id), ["9", "8"])
        XCTAssertEqual(transport.requests.count, 2, "stops once a page reaches before midnight")
    }

    func testSaysWhenThereAreMoreRunsThanItReads() async throws {
        let page = #"{"data":[{"id":"9","status":"success","startedAt":"2026-12-02T12:00:00Z","workflowId":"w1"}],"nextCursor":"c"}"#
        let transport = KeyedFakeTransport([
            "/api/v1/executions?limit=100": (200, page), "/api/v1/executions?limit=100&cursor=c": (200, page),
        ])
        let client = N8nClient(server: URL(string: "http://localhost:5678")!, key: "k", transport: transport)
        let answer = try await client.executions(since: .distantPast)
        XCTAssertTrue(answer.isCut)
        XCTAssertEqual(transport.requests.count, N8nClient.maxPages)
    }
}
