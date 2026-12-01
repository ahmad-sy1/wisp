import XCTest

/// Trimmed to the fields wisp reads, after the documented `/v6/deployments` answer.
private let deploymentList = """
    {"deployments":[
     {"uid":"d1","name":"rihlah","url":"rihlah-abc.vercel.app","state":"BUILDING","target":null,
      "created":1800000000000,"buildingAt":1800000002000,
      "meta":{"githubCommitRef":"feat/trip-split","githubCommitMessage":"feat: split costs per person\\n\\nbody","githubPrId":"52"}},
     {"uid":"d2","name":"website","url":"website-xyz.vercel.app","readyState":"ERROR","target":"production",
      "created":1799999000000,"buildingAt":1799999001000,"ready":1799999069000,
      "inspectorUrl":"https://vercel.com/me/website/d2",
      "meta":{"githubCommitRef":"main","githubCommitMessage":"fix: nav on mobile","githubCommitSha":"abc123",
              "githubOrg":"me","githubRepo":"website"}},
     {"uid":"d0","name":"website","url":"website-old.vercel.app","state":"READY","target":"production",
      "created":1799990000000,"meta":{}}
    ]}
    """

final class VercelParserTests: XCTestCase {
    func testDeploymentsReadStateTargetGitAndTimes() throws {
        let list = try VercelParser.deployments(Data(deploymentList.utf8), teamID: "team_1")
        XCTAssertEqual(list.map(\.state), [.building, .error, .ready])
        let building = list[0]
        XCTAssertFalse(building.isProduction)
        XCTAssertEqual(building.branch, "feat/trip-split")
        XCTAssertEqual(building.commitMessage, "feat: split costs per person", "only the first line")
        XCTAssertEqual(building.pullRequest, 52)
        XCTAssertEqual(building.started, Date(timeIntervalSince1970: 1_800_000_002))
        XCTAssertNil(building.duration)
        let failed = list[1]
        XCTAssertTrue(failed.isProduction)
        XCTAssertEqual(failed.duration, 68)
        XCTAssertEqual(failed.commitURL?.absoluteString, "https://github.com/me/website/commit/abc123")
        XCTAssertEqual(failed.teamID, "team_1")
    }

    func testLatestPerProjectPutsBuildsThenFailuresFirst() throws {
        let latest = VercelParser.latestPerProject(try VercelParser.deployments(Data(deploymentList.utf8), teamID: nil))
        XCTAssertEqual(latest.map(\.id), ["d1", "d2"], "the older website deploy is hidden behind its newest")
    }

    func testBuildLogKeepsOutputLinesOldestFirst() throws {
        let json = """
            [{"type":"stdout","created":3,"payload":{"text":"Error: Command \\"next build\\" exited with 1"}},
             {"type":"delimiter","created":0,"payload":{"text":"Build"}},
             {"type":"command","created":1,"text":"Running \\"next build\\""},
             {"type":"stderr","created":2,"payload":{"text":"./app/nav.tsx:24:7\\nType error: Property 'open' does not exist"}}]
            """
        let lines = try VercelParser.buildLog(Data(json.utf8))
        XCTAssertEqual(lines.first, "Running \"next build\"")
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(LogText.reason(in: lines), "Error: Command \"next build\" exited with 1")
    }

    func testUserAndTeams() throws {
        XCTAssertEqual(try VercelParser.username(Data(#"{"user":{"username":"ahmad-sy1","name":"Ahmad"}}"#.utf8)), "ahmad-sy1")
        XCTAssertEqual(try VercelParser.teams(Data(#"{"teams":[{"id":"team_a"},{"id":"team_b"}]}"#.utf8)), ["team_a", "team_b"])
    }
}

final class VercelWatchTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func deployment(
        _ id: String, project: String = "website", _ state: VercelDeployment.State, production: Bool = true, minutes: Double = 0
    ) -> VercelDeployment {
        VercelDeployment(
            id: id, project: project, url: "x", state: state, isProduction: production,
            created: now.addingTimeInterval(minutes * 60), buildingAt: nil, readyAt: nil, branch: "main",
            commitMessage: nil, commitURL: nil, pullRequest: nil, inspectorURL: nil, teamID: nil)
    }

    func testTheFirstAnswerOnlySetsTheScene() {
        var watch = VercelWatch()
        XCTAssertEqual(watch.update(with: [deployment("d1", .error)], now: now), [])
        XCTAssertEqual(watch.compacts(now: now), [], "an old failure doesn't count")
    }

    func testABuildThatFailsPeeksAndCountsUntilYouLook() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("d1", .building)], now: now)
        XCTAssertEqual(watch.compacts(now: now), [.building(since: now)])
        XCTAssertEqual(watch.interval, 5)
        let failed = deployment("d1", .error)
        XCTAssertEqual(watch.update(with: [failed], now: now), [.failed(failed)])
        XCTAssertEqual(watch.compacts(now: now), [.failed])
        XCTAssertEqual(watch.interval, 60)
        watch.acknowledge()
        XCTAssertEqual(watch.compacts(now: now), [])
        XCTAssertEqual(watch.update(with: [failed], now: now), [], "no second peek")
    }

    func testAProductionDeployGoingLiveShowsTenSeconds() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("d1", .building)], now: now)
        let live = deployment("d1", .ready)
        XCTAssertEqual(watch.update(with: [live], now: now), [.live(live)])
        XCTAssertEqual(watch.compacts(now: now.addingTimeInterval(9)), [.live])
        XCTAssertEqual(watch.compacts(now: now.addingTimeInterval(VercelWatch.liveFor + 1)), [])
    }

    func testAPreviewGoingReadyIsQuiet() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("p1", .building, production: false)], now: now)
        XCTAssertEqual(watch.update(with: [deployment("p1", .ready, production: false)], now: now), [])
    }

    func testAFailureBehindANewerDeployIsNoNews() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("new", .building, minutes: 5), deployment("old", .building)], now: now)
        XCTAssertEqual(
            watch.update(with: [deployment("new", .building, minutes: 5), deployment("old", .error)], now: now), [])
    }

    func testADeployThatDropsOutOfOneAnswerIsNotNewWhenItReturns() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("d1", .building)], now: now)
        _ = watch.update(with: [deployment("d1", .ready)], now: now)
        _ = watch.update(with: [], now: now.addingTimeInterval(60))
        XCTAssertEqual(watch.update(with: [deployment("d1", .ready)], now: now.addingTimeInterval(120)), [])
    }

    func testAnOldFailureFromATeamThatAnsweredLateIsNoNews() {
        var watch = VercelWatch()
        _ = watch.update(with: [deployment("a", project: "mine", .ready, minutes: -10)], now: now)
        let old = deployment("t1", project: "team-site", .error, minutes: -3 * 24 * 60)
        XCTAssertEqual(
            watch.update(with: [deployment("a", project: "mine", .ready, minutes: -10), old], now: now.addingTimeInterval(60)), [])
        XCTAssertEqual(watch.compacts(now: now.addingTimeInterval(60)), [], "not on the closed notch either")
        // A new one from that team still counts.
        let fresh = deployment("t2", project: "team-site", .error, minutes: 1)
        XCTAssertEqual(watch.update(with: [old, fresh], now: now.addingTimeInterval(120)), [.failed(fresh)])
    }

    func testSeenFailuresSurviveARestart() {
        var watch = VercelWatch(seenFailures: ["d1"])
        _ = watch.update(with: [deployment("x", project: "other", .ready)], now: now)
        XCTAssertEqual(watch.update(with: [deployment("x", project: "other", .ready), deployment("d1", .error)], now: now), [])
    }
}

/// Answers by path and remembers what was asked.
private final class VercelTransport: HTTPTransport, @unchecked Sendable {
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

final class VercelClientTests: XCTestCase {
    private func list(_ id: String, _ name: String) -> String {
        #"{"deployments":[{"uid":"\#(id)","name":"\#(name)","state":"READY","created":1800000000000}]}"#
    }

    func testDeploymentsComeFromTheAccountAndEachTeamAndSkipATeamWithoutAccess() async throws {
        let transport = VercelTransport([
            "/v2/teams": (200, #"{"teams":[{"id":"team_a"},{"id":"team_b"}]}"#),
            "/v6/deployments?limit=20": (200, list("p1", "mine")),
            "/v6/deployments?limit=20&teamId=team_a": (200, list("t1", "theirs")),
            "/v6/deployments?limit=20&teamId=team_b": (403, #"{"error":{"code":"forbidden"}}"#),
        ])
        let deployments = try await VercelClient(token: "tok", transport: transport).deployments()
        XCTAssertEqual(Set(deployments.map(\.id)), ["p1", "t1"])
        XCTAssertEqual(deployments.first { $0.id == "t1" }?.teamID, "team_a")
        XCTAssertTrue(transport.requests.allSatisfy { $0.headers["Authorization"] == "Bearer tok" })
    }

    func testARefusedTokenIsRejected() async {
        let transport = VercelTransport(["/v2/user": (401, #"{"error":{"code":"forbidden"}}"#)])
        do {
            _ = try await VercelClient(token: "old", transport: transport).username()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? VercelError, .rejected)
        }
    }

    func testRedeploySendsTheSourceAndTargetToTheRightTeam() async throws {
        let transport = VercelTransport(["/v13/deployments?forceNew=1&teamId=team_a": (200, "{}")])
        let deployment = VercelDeployment(
            id: "d2", project: "website", url: "x", state: .error, isProduction: true, created: Date(), buildingAt: nil,
            readyAt: nil, branch: "main", commitMessage: nil, commitURL: nil, pullRequest: nil, inspectorURL: nil,
            teamID: "team_a")
        try await VercelClient(token: "tok", transport: transport).redeploy(deployment)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.method, "POST")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: String])
        XCTAssertEqual(body, ["name": "website", "deploymentId": "d2", "target": "production"])
    }
}
