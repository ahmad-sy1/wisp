import Foundation

/// One line of `GET /events`, container events only.
struct DockerEvent: Equatable, Sendable {
    let action: String
    let id: String
    let attributes: [String: String]
    let time: Date

    var name: String { attributes["com.docker.compose.service"] ?? attributes["name"] ?? String(id.prefix(12)) }
    var project: String? { attributes["com.docker.compose.project"] }

    private struct Line: Decodable {
        struct Actor: Decodable {
            let ID: String?
            let Attributes: [String: String]?
        }

        let `Type`: String?
        let Action: String?
        let Actor: Actor?
        let time: Double?
    }

    static func parse(_ data: Data) -> DockerEvent? {
        guard let line = try? JSONDecoder().decode(Line.self, from: data), line.Type == "container",
            let action = line.Action, let id = line.Actor?.ID
        else { return nil }
        return DockerEvent(
            action: action, id: id, attributes: line.Actor?.Attributes ?? [:],
            time: line.time.map { Date(timeIntervalSince1970: $0) } ?? Date())
    }
}

/// A container that stopped by itself with an error.
struct DockerCrash: Equatable, Sendable {
    let containerID: String
    let name: String
    let project: String?
    let exitCode: Int
    /// The log line that says why, once it has been read.
    var reason: String?
    let time: Date
}

/// What the closed notch may show about Docker (board *Dichte notch · statussen*). Pulling
/// and building are left out: the engine only tells the client that started them.
enum DockerCompact: Equatable, Sendable {
    case crashed(count: Int)
    case unhealthy(count: Int)
    case starting(ready: Int, total: Int)
}

/// Turns the event stream into crashes, unhealthy containers and projects that are starting.
/// Free of clocks and sockets: the store passes events and the time in.
struct DockerTracker: Equatable, Sendable {
    /// By container ID.
    private(set) var crashes: [String: DockerCrash] = [:]
    private(set) var unhealthy: Set<String> = []
    /// Seen in the tab: no longer counted on the closed notch.
    private(set) var acknowledged: Set<String> = []
    /// A `kill` comes before the `die` of `docker stop` and `compose down`.
    private var kills: [String: Date] = [:]
    /// When the last peek for a container went out, so a container that keeps crashing peeks once.
    private var peeked: [String: Date] = [:]
    /// Projects that got a `start`, and since when.
    private(set) var starting: [String: Date] = [:]

    /// A stop asked for within this long before the `die` doesn't count as a crash.
    static let killWindow: TimeInterval = 15
    /// A container that crashes again within this long doesn't peek again.
    static let peekPause: TimeInterval = 5 * 60
    /// Starting that takes longer than this is no longer shown; a crash would show instead.
    static let startingLimit: TimeInterval = 3 * 60

    /// Handles one event; a crash that should peek comes back.
    mutating func handle(_ event: DockerEvent) -> DockerCrash? {
        let id = event.id
        switch event.action {
        case "kill", "stop":
            kills[id] = event.time
        case "die":
            unhealthy.remove(id)
            let code = Int(event.attributes["exitCode"] ?? "") ?? 0
            let askedToStop = kills[id].map { event.time.timeIntervalSince($0) < Self.killWindow } ?? false
            kills[id] = nil
            guard code != 0, !askedToStop else { return nil }
            let crash = DockerCrash(
                containerID: id, name: event.name, project: event.project, exitCode: code, time: event.time)
            crashes[id] = crash
            acknowledged.remove(id)
            if let last = peeked[id], event.time.timeIntervalSince(last) < Self.peekPause { return nil }
            peeked[id] = event.time
            return crash
        case "oom":
            kills[id] = nil
        case "start":
            crashes[id] = nil
            unhealthy.remove(id)
            if let project = event.project, starting[project] == nil { starting[project] = event.time }
        case "destroy":
            crashes[id] = nil
            unhealthy.remove(id)
            acknowledged.remove(id)
            peeked[id] = nil
        case "health_status: unhealthy":
            if !unhealthy.contains(id) { acknowledged.remove(id) }
            unhealthy.insert(id)
        case "health_status: healthy":
            unhealthy.remove(id)
        default:
            break
        }
        return nil
    }

    mutating func setReason(_ reason: String?, for id: String) {
        crashes[id]?.reason = reason
    }

    /// You looked at the Docker tab.
    mutating func acknowledge() {
        acknowledged.formUnion(crashes.keys)
        acknowledged.formUnion(unhealthy)
    }

    /// Takes the containers as they are now: unhealthy ones found on connecting count too,
    /// and a project stops starting once everything in it is ready, or after `startingLimit`.
    mutating func update(with containers: [DockerContainer], now: Date) {
        let ids = Set(containers.map(\.id))
        crashes = crashes.filter { ids.contains($0.key) }
        for container in containers where container.health == .unhealthy && container.isRunning {
            unhealthy.insert(container.id)
        }
        unhealthy = unhealthy.filter { id in containers.contains { $0.id == id && $0.health == .unhealthy } }
        for (project, since) in starting {
            let members = containers.filter { $0.project == project }
            let done = !members.isEmpty && members.allSatisfy { $0.isReady || !$0.isRunning && $0.state != .created }
            if done || members.isEmpty || now.timeIntervalSince(since) > Self.startingLimit {
                starting[project] = nil
            }
        }
    }

    /// Most important first; one of each kind.
    func compacts(containers: [DockerContainer]) -> [DockerCompact] {
        var result: [DockerCompact] = []
        let crashed = crashes.keys.filter { !acknowledged.contains($0) }.count
        if crashed > 0 { result.append(.crashed(count: crashed)) }
        let sick = unhealthy.subtracting(acknowledged).count
        if sick > 0 { result.append(.unhealthy(count: sick)) }
        let members = containers.filter { $0.project.map { starting[$0] != nil } ?? false }
        if !members.isEmpty {
            result.append(.starting(ready: members.filter(\.isReady).count, total: members.count))
        }
        return result
    }
}
