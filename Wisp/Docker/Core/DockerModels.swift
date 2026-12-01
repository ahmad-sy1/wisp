import Foundation

/// Where the Docker engine listens. wisp only talks to a socket on this Mac.
enum DockerSource: String, CaseIterable, Sendable, Identifiable {
    case orbstack, dockerDesktop, colima, rancher, system

    var id: String { rawValue }

    var name: String {
        switch self {
        case .orbstack: "OrbStack"
        case .dockerDesktop: "Docker Desktop"
        case .colima: "Colima"
        case .rancher: "Rancher Desktop"
        case .system: "Docker"
        }
    }

    /// Relative to the home folder, except `system`.
    var socketPath: String {
        let home = NSHomeDirectory()
        switch self {
        case .orbstack: return home + "/.orbstack/run/docker.sock"
        case .dockerDesktop: return home + "/.docker/run/docker.sock"
        case .colima: return home + "/.colima/default/docker.sock"
        case .rancher: return home + "/.rd/docker.sock"
        case .system: return "/var/run/docker.sock"
        }
    }

    /// The app that starts this engine, when it has one.
    var bundleID: String? {
        switch self {
        case .orbstack: "dev.kdrag0n.MacVirt"
        case .dockerDesktop: "com.docker.docker"
        case .rancher: "io.rancherdesktop.app"
        case .colima, .system: nil
        }
    }

    /// The first source whose socket exists, in the order above; `nil` when there is none.
    static func detect(exists: (String) -> Bool) -> DockerSource? {
        allCases.first { exists($0.socketPath) }
    }
}

/// One container, as the engine lists it.
struct DockerContainer: Equatable, Sendable, Identifiable {
    enum State: String, Equatable, Sendable {
        case created, running, paused, restarting, removing, exited, dead
    }

    enum Health: Equatable, Sendable {
        case none, starting, healthy, unhealthy
    }

    struct Port: Equatable, Sendable, Comparable {
        let host: Int
        let container: Int

        static func < (lhs: Port, rhs: Port) -> Bool { lhs.host < rhs.host }
    }

    let id: String
    /// Without the leading slash.
    let name: String
    let image: String
    let state: State
    let health: Health
    /// Only known for a stopped container ("Exited (1) 2 minutes ago").
    let exitCode: Int?
    /// Published TCP ports, lowest host port first.
    let ports: [Port]
    let project: String?
    let service: String?
    let workingDir: String?
    let created: Date

    /// The Compose service, or else the container's own name.
    var displayName: String { service ?? name }

    var isRunning: Bool { state == .running || state == .restarting }

    /// Running and, if it has a health check, healthy.
    var isReady: Bool { state == .running && (health == .none || health == .healthy) }
}

/// A Compose project, or a container on its own.
struct DockerProject: Equatable, Sendable, Identifiable {
    enum Condition: Equatable, Sendable {
        /// Everything is running.
        case running
        /// Something in it stopped with an error, or is unhealthy, while the rest runs.
        case problem
        /// Nothing runs.
        case stopped
    }

    let name: String
    /// The Compose folder, `~` for the home folder; the image for a container on its own.
    let detail: String
    let containers: [DockerContainer]

    var id: String { name }
    var running: Int { containers.filter(\.isRunning).count }
    var total: Int { containers.count }

    /// Containers that stopped with an error while the project runs, or are unhealthy.
    var troubled: [DockerContainer] {
        guard running > 0 else { return [] }
        return containers.filter { $0.health == .unhealthy || (!$0.isRunning && ($0.exitCode ?? 0) != 0) }
    }

    var condition: Condition {
        if running == 0 { return .stopped }
        return troubled.isEmpty ? .running : .problem
    }

    /// The port to open in the browser (*Open :3000*): one that serves a web page inside the
    /// container (80, 3000, 8080…) if there is one, or else the lowest published port.
    var port: Int? {
        let ports = containers.filter(\.isRunning).flatMap(\.ports)
        for web in Self.webPorts {
            if let match = ports.filter({ $0.container == web }).min() { return match.host }
        }
        return ports.min()?.host
    }

    private static let webPorts = [80, 443, 3000, 5173, 8080, 8000, 4321, 4200, 5000, 8888]
}

enum DockerParser {
    private struct Item: Decodable {
        struct Port: Decodable {
            let PrivatePort: Int?
            let PublicPort: Int?
            let `Type`: String?
        }

        let Id: String
        let Names: [String]?
        let Image: String?
        let State: String?
        let Status: String?
        let Ports: [Port]?
        let Labels: [String: String]?
        let Created: Double?
    }

    /// `GET /containers/json?all=1`.
    static func containers(_ data: Data) throws -> [DockerContainer] {
        try JSONDecoder().decode([Item].self, from: data).map { item in
            let status = item.Status ?? ""
            let labels = item.Labels ?? [:]
            var ports: [DockerContainer.Port] = []
            for port in item.Ports ?? [] where port.Type == "tcp" {
                guard let host = port.PublicPort, let inside = port.PrivatePort else { continue }
                let mapped = DockerContainer.Port(host: host, container: inside)
                if !ports.contains(mapped) { ports.append(mapped) }
            }
            return DockerContainer(
                id: item.Id,
                name: String((item.Names?.first ?? item.Id.prefix(12).description).drop { $0 == "/" }),
                image: item.Image ?? "",
                state: DockerContainer.State(rawValue: item.State ?? "") ?? .exited,
                health: health(in: status),
                exitCode: exitCode(in: status),
                ports: ports.sorted(),
                project: labels["com.docker.compose.project"],
                service: labels["com.docker.compose.service"],
                workingDir: labels["com.docker.compose.project.working_dir"],
                created: Date(timeIntervalSince1970: item.Created ?? 0))
        }
    }

    static func health(in status: String) -> DockerContainer.Health {
        if status.contains("(unhealthy)") { return .unhealthy }
        if status.contains("(healthy)") { return .healthy }
        if status.contains("health: starting") { return .starting }
        return .none
    }

    /// "Exited (137) 3 days ago" → 137.
    static func exitCode(in status: String) -> Int? {
        guard status.hasPrefix("Exited ("), let close = status.firstIndex(of: ")") else { return nil }
        return Int(status[status.index(status.startIndex, offsetBy: 8)..<close])
    }

    /// Projects with trouble first, then running ones, then stopped ones; newest first within each.
    static func projects(_ containers: [DockerContainer], home: String = NSHomeDirectory()) -> [DockerProject] {
        var groups: [String: [DockerContainer]] = [:]
        var details: [String: String] = [:]
        for container in containers {
            let key = container.project ?? container.name
            groups[key, default: []].append(container)
            if details[key] == nil {
                if let folder = container.workingDir {
                    details[key] = folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder
                } else if container.project == nil {
                    details[key] = container.image
                }
            }
        }
        let projects = groups.map { name, members in
            DockerProject(
                name: name, detail: details[name] ?? "",
                containers: members.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending })
        }
        func rank(_ project: DockerProject) -> Int {
            switch project.condition {
            case .problem: 0
            case .running: 1
            case .stopped: 2
            }
        }
        func newest(_ project: DockerProject) -> Date { project.containers.map(\.created).max() ?? .distantPast }
        return projects.sorted {
            rank($0) != rank($1) ? rank($0) < rank($1) : newest($0) > newest($1)
        }
    }

    private struct Inspect: Decodable {
        struct State: Decodable {
            let StartedAt: String?
            let FinishedAt: String?
            let ExitCode: Int?
            let OOMKilled: Bool?
        }

        let State: State?
    }

    /// `GET /containers/{id}/json`: when it started or stopped.
    static func times(_ data: Data) -> (started: Date?, finished: Date?) {
        guard let inspect = try? JSONDecoder().decode(Inspect.self, from: data) else { return (nil, nil) }
        // A container that never stopped reports 0001-01-01.
        func date(_ text: String?) -> Date? {
            guard let text, !text.hasPrefix("0001") else { return nil }
            return DockerLogs.parseTime(text)
        }
        return (date(inspect.State?.StartedAt), date(inspect.State?.FinishedAt))
    }

    private struct Stats: Decodable {
        struct CPU: Decodable {
            struct Usage: Decodable { let total_usage: Double? }
            let cpu_usage: Usage?
            let system_cpu_usage: Double?
            let online_cpus: Double?
        }

        struct Memory: Decodable {
            struct Inner: Decodable { let inactive_file: Double? }
            let usage: Double?
            let stats: Inner?
        }

        let cpu_stats: CPU?
        let precpu_stats: CPU?
        let memory_stats: Memory?
    }

    /// `GET /containers/{id}/stats?stream=false`: CPU in percent of one core, memory in bytes,
    /// worked out the way `docker stats` does.
    static func usage(_ data: Data) -> (cpu: Double?, memory: Double?) {
        guard let stats = try? JSONDecoder().decode(Stats.self, from: data) else { return (nil, nil) }
        var cpu: Double?
        if let now = stats.cpu_stats, let before = stats.precpu_stats,
            let total = now.cpu_usage?.total_usage, let totalBefore = before.cpu_usage?.total_usage,
            let system = now.system_cpu_usage, let systemBefore = before.system_cpu_usage, system > systemBefore
        {
            cpu = (total - totalBefore) / (system - systemBefore) * (now.online_cpus ?? 1) * 100
        }
        var memory: Double?
        if let usage = stats.memory_stats?.usage {
            memory = usage - (stats.memory_stats?.stats?.inactive_file ?? 0)
        }
        return (cpu, memory)
    }
}
