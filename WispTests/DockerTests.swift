import XCTest

/// Trimmed to the fields wisp reads, after what Docker 27 answers.
private let containerList = """
    [
     {"Id":"api1","Names":["/rihlah-api-1"],"Image":"node:22-alpine","State":"exited","Status":"Exited (1) 2 minutes ago",
      "Ports":[],"Created":1700000300,
      "Labels":{"com.docker.compose.project":"rihlah","com.docker.compose.service":"api",
                "com.docker.compose.project.working_dir":"/Users/me/dev/rihlah"}},
     {"Id":"db1","Names":["/rihlah-db-1"],"Image":"postgres:17","State":"running","Status":"Up 2 hours (healthy)",
      "Ports":[{"IP":"0.0.0.0","PrivatePort":5432,"PublicPort":5432,"Type":"tcp"},
               {"IP":"::","PrivatePort":5432,"PublicPort":5432,"Type":"tcp"}],"Created":1700000200,
      "Labels":{"com.docker.compose.project":"rihlah","com.docker.compose.service":"db",
                "com.docker.compose.project.working_dir":"/Users/me/dev/rihlah"}},
     {"Id":"web1","Names":["/calc-web-1"],"Image":"nginx","State":"running","Status":"Up 5 minutes",
      "Ports":[{"PrivatePort":80,"PublicPort":3000,"Type":"tcp"},{"PrivatePort":53,"PublicPort":53,"Type":"udp"}],
      "Created":1700000100,"Labels":{"com.docker.compose.project":"calc","com.docker.compose.service":"web"}},
     {"Id":"lone","Names":["/stoic_moser"],"Image":"postgres:17","State":"exited","Status":"Exited (1) 2 months ago",
      "Ports":[],"Created":1600000000,"Labels":{}}
    ]
    """

final class DockerParserTests: XCTestCase {
    func testContainersReadStateHealthExitCodeAndTCPPortsOnce() throws {
        let containers = try DockerParser.containers(Data(containerList.utf8))
        XCTAssertEqual(containers.count, 4)
        let api = containers[0]
        XCTAssertEqual(api.name, "rihlah-api-1")
        XCTAssertEqual(api.displayName, "api")
        XCTAssertEqual(api.state, .exited)
        XCTAssertEqual(api.exitCode, 1)
        XCTAssertEqual(containers[1].health, .healthy)
        XCTAssertEqual(containers[1].ports, [.init(host: 5432, container: 5432)])
        XCTAssertEqual(containers[2].ports, [.init(host: 3000, container: 80)], "UDP ports are left out")
        XCTAssertEqual(containers[3].displayName, "stoic_moser")
    }

    func testStatusWords() {
        XCTAssertEqual(DockerParser.health(in: "Up 3 seconds (health: starting)"), .starting)
        XCTAssertEqual(DockerParser.health(in: "Up 1 hour (unhealthy)"), .unhealthy)
        XCTAssertEqual(DockerParser.health(in: "Up 1 hour"), .none)
        XCTAssertEqual(DockerParser.exitCode(in: "Exited (137) 3 days ago"), 137)
        XCTAssertNil(DockerParser.exitCode(in: "Up 2 hours"))
    }

    func testProjectsPutTroubleFirstAndAStoppedLoneContainerLast() throws {
        let projects = DockerParser.projects(try DockerParser.containers(Data(containerList.utf8)), home: "/Users/me")
        XCTAssertEqual(projects.map(\.name), ["rihlah", "calc", "stoic_moser"])
        let rihlah = projects[0]
        XCTAssertEqual(rihlah.condition, .problem)
        XCTAssertEqual(rihlah.detail, "~/dev/rihlah")
        XCTAssertEqual("\(rihlah.running)/\(rihlah.total)", "1/2")
        XCTAssertEqual(rihlah.troubled.map(\.displayName), ["api"])
        XCTAssertEqual(projects[1].port, 3000)
        XCTAssertEqual(projects[0].port, 5432, "no web port: the lowest one")
        XCTAssertEqual(projects[2].condition, .stopped, "an error exit counts only while the rest runs")
        XCTAssertEqual(projects[2].detail, "postgres:17")
    }

    func testSourceDetectionTakesTheFirstSocketThatExists() {
        let desktop = DockerSource.dockerDesktop.socketPath
        XCTAssertEqual(DockerSource.detect { $0 == desktop }, .dockerDesktop)
        XCTAssertEqual(DockerSource.detect { _ in true }, .orbstack)
        XCTAssertNil(DockerSource.detect { _ in false })
    }

    func testUsageWorksOutCPUTheWayDockerStatsDoes() {
        let json = """
            {"cpu_stats":{"cpu_usage":{"total_usage":2000},"system_cpu_usage":20000,"online_cpus":4},
             "precpu_stats":{"cpu_usage":{"total_usage":1000},"system_cpu_usage":10000},
             "memory_stats":{"usage":104857600,"stats":{"inactive_file":4857600}}}
            """
        let usage = DockerParser.usage(Data(json.utf8))
        XCTAssertEqual(usage.cpu ?? 0, 40, accuracy: 0.001)
        XCTAssertEqual(usage.memory, 100_000_000)
    }
}

final class DockerWireTests: XCTestCase {
    func testChunkedBodyArrivingInPieces() {
        var decoder = ChunkedDecoder()
        let raw = Data("5\r\nhello\r\n7\r\n, world\r\n0\r\n\r\n".utf8)
        var output = Data()
        for byte in raw { output.append(decoder.feed(Data([byte]))) }
        XCTAssertEqual(String(decoding: output, as: UTF8.self), "hello, world")
        XCTAssertTrue(decoder.finished)
    }

    func testParseAChunkedResponse() throws {
        let raw = Data("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nTransfer-Encoding: chunked\r\n\r\n2\r\n[]\r\n0\r\n\r\n".utf8)
        let response = try HTTPWire.parse(raw)
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.headers["content-type"], "application/json")
        XCTAssertEqual(String(decoding: response.body, as: UTF8.self), "[]")
    }

    func testParseNoContent() throws {
        let response = try HTTPWire.parse(Data("HTTP/1.1 204 No Content\r\nServer: Docker\r\n\r\n".utf8))
        XCTAssertEqual(response.status, 204)
        XCTAssertTrue(response.body.isEmpty)
    }

    func testRequestLine() {
        let text = String(decoding: HTTPWire.request(method: "POST", path: "/v1.41/containers/x/restart"), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("POST /v1.41/containers/x/restart HTTP/1.1\r\n"))
        XCTAssertTrue(text.contains("Content-Length: 0\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\n"))
    }

    func testLinesSplitAcrossReads() {
        var splitter = LineSplitter()
        XCTAssertEqual(splitter.feed(Data("{\"a\":1}\n{\"b\"".utf8)).count, 1)
        XCTAssertEqual(splitter.feed(Data(":2}\n".utf8)).map { String(decoding: $0, as: UTF8.self) }, ["{\"b\":2}"])
    }

    func testMultiplexedLogsWithTimestamps() {
        func frame(_ stream: UInt8, _ text: String) -> Data {
            let payload = Data(text.utf8)
            let size = UInt32(payload.count).bigEndian
            var data = Data([stream, 0, 0, 0])
            withUnsafeBytes(of: size) { data.append(contentsOf: $0) }
            return data + payload
        }
        let data =
            frame(1, "2026-12-01T19:18:02.123456789Z Server listening on :3000\n")
            + frame(2, "2026-12-01T19:19:16.000000001Z Error: ECONNREFUSED 172.18.0.2:5432\n")
        let lines = DockerLogs.lines(from: data)
        XCTAssertEqual(lines.map(\.text), ["Server listening on :3000", "Error: ECONNREFUSED 172.18.0.2:5432"])
        XCTAssertEqual(lines.map(\.stream), [.stdout, .stderr])
        let expected = ISO8601DateFormatter().date(from: "2026-12-01T19:18:02Z")!.addingTimeInterval(0.123)
        XCTAssertEqual(lines[0].time?.timeIntervalSince1970 ?? 0, expected.timeIntervalSince1970, accuracy: 0.001)
    }

    func testPlainLogsFromATTYContainer() {
        XCTAssertEqual(DockerLogs.lines(from: Data("hello\nworld\n".utf8)).map(\.text), ["hello", "world"])
    }

    func testReasonPrefersTheErrorOverTheStackAndTheLastLine() {
        let lines = [
            "Connecting to postgres:5432", "Retry 3/3 · connection refused", "Error: ECONNREFUSED 172.18.0.2:5432",
            "    at TCPConnectWrap.afterConnect", "Process exited",
        ].map { DockerLogLine(stream: .stdout, time: nil, text: $0) }
        XCTAssertEqual(DockerLogs.reason(in: lines), "Error: ECONNREFUSED 172.18.0.2:5432")
        XCTAssertEqual(DockerLogs.tone(of: "Retry 3/3 · connection refused"), .warning)
        XCTAssertEqual(DockerLogs.tone(of: "    at TCPConnectWrap.afterConnect"), .error)
        XCTAssertEqual(DockerLogs.tone(of: "GET /trips 200 · 12ms"), .normal)
    }
}

final class DockerTrackerTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(_ action: String, _ id: String = "api1", at seconds: TimeInterval = 0, exit: Int? = nil) -> DockerEvent {
        var attributes = ["name": "rihlah-api-1", "com.docker.compose.project": "rihlah", "com.docker.compose.service": "api"]
        if let exit { attributes["exitCode"] = "\(exit)" }
        return DockerEvent(action: action, id: id, attributes: attributes, time: start.addingTimeInterval(seconds))
    }

    func testParsesAContainerEventAndSkipsOthers() {
        let line = #"{"Type":"container","Action":"die","Actor":{"ID":"abc","Attributes":{"exitCode":"1","name":"x"}},"time":1800000000}"#
        let parsed = DockerEvent.parse(Data(line.utf8))
        XCTAssertEqual(parsed?.action, "die")
        XCTAssertEqual(parsed?.attributes["exitCode"], "1")
        XCTAssertNil(DockerEvent.parse(Data(#"{"Type":"network","Action":"connect","Actor":{"ID":"n"}}"#.utf8)))
    }

    func testAnErrorExitIsACrashThatPeeks() {
        var tracker = DockerTracker()
        let crash = tracker.handle(event("die", exit: 1))
        XCTAssertEqual(crash?.name, "api")
        XCTAssertEqual(crash?.project, "rihlah")
        XCTAssertEqual(crash?.exitCode, 1)
        XCTAssertEqual(tracker.compacts(containers: []), [.crashed(count: 1)])
    }

    func testStoppingIsNoCrashAndACleanExitNeither() {
        var tracker = DockerTracker()
        _ = tracker.handle(event("kill", at: 0))
        XCTAssertNil(tracker.handle(event("die", at: 2, exit: 137)), "docker stop ends in a kill")
        XCTAssertNil(tracker.handle(event("die", "other", at: 3, exit: 0)))
        XCTAssertTrue(tracker.crashes.isEmpty)
        // A kill long ago doesn't excuse a later crash.
        _ = tracker.handle(event("kill", at: 10))
        XCTAssertNotNil(tracker.handle(event("die", at: 10 + DockerTracker.killWindow + 1, exit: 1)))
    }

    func testACrashLoopPeeksOnceButStaysCounted() {
        var tracker = DockerTracker()
        XCTAssertNotNil(tracker.handle(event("die", at: 0, exit: 1)))
        _ = tracker.handle(event("start", at: 5))
        XCTAssertTrue(tracker.crashes.isEmpty, "a start clears the crash")
        XCTAssertNil(tracker.handle(event("die", at: 10, exit: 1)), "too soon to peek again")
        XCTAssertEqual(tracker.crashes.count, 1)
        XCTAssertNotNil(tracker.handle(event("die", at: 10 + DockerTracker.peekPause, exit: 1)))
    }

    func testLookingAcknowledgesUntilItHappensAgain() {
        var tracker = DockerTracker()
        _ = tracker.handle(event("die", exit: 1))
        _ = tracker.handle(event("health_status: unhealthy", "db1"))
        XCTAssertEqual(tracker.compacts(containers: []), [.crashed(count: 1), .unhealthy(count: 1)])
        tracker.acknowledge()
        XCTAssertEqual(tracker.compacts(containers: []), [])
        _ = tracker.handle(event("health_status: healthy", "db1"))
        _ = tracker.handle(event("health_status: unhealthy", "db1"))
        XCTAssertEqual(tracker.compacts(containers: []), [.unhealthy(count: 1)])
    }

    private func container(_ id: String, _ state: DockerContainer.State, _ health: DockerContainer.Health = .none) -> DockerContainer {
        DockerContainer(
            id: id, name: id, image: "x", state: state, health: health, exitCode: nil, ports: [], project: "rihlah",
            service: id, workingDir: nil, created: start)
    }

    func testAStartingProjectCountsReadyContainersUntilAllAre() {
        var tracker = DockerTracker()
        _ = tracker.handle(event("start", "a"))
        let partly = [container("a", .running), container("b", .running, .starting), container("c", .created)]
        tracker.update(with: partly, now: start.addingTimeInterval(5))
        XCTAssertEqual(tracker.compacts(containers: partly), [.starting(ready: 1, total: 3)])
        let ready = [container("a", .running), container("b", .running, .healthy), container("c", .running)]
        tracker.update(with: ready, now: start.addingTimeInterval(20))
        XCTAssertEqual(tracker.compacts(containers: ready), [])
    }

    func testStartingGivesUpAfterTheLimit() {
        var tracker = DockerTracker()
        _ = tracker.handle(event("start", "a"))
        let stuck = [container("a", .running, .starting)]
        tracker.update(with: stuck, now: start.addingTimeInterval(DockerTracker.startingLimit + 1))
        XCTAssertEqual(tracker.compacts(containers: stuck), [])
    }

    func testUnhealthyFoundOnConnectingCounts() {
        var tracker = DockerTracker()
        let list = [container("db", .running, .unhealthy)]
        tracker.update(with: list, now: start)
        XCTAssertEqual(tracker.compacts(containers: list), [.unhealthy(count: 1)])
    }
}
