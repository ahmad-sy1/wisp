import Foundation

/// One deployment, as Vercel lists it.
struct VercelDeployment: Equatable, Sendable, Identifiable {
    enum State: String, Equatable, Sendable {
        case queued, building, ready, error, canceled

        /// Vercel's words: QUEUED, INITIALIZING, BUILDING, READY, ERROR, CANCELED.
        init(vercel: String) {
            switch vercel.uppercased() {
            case "BUILDING": self = .building
            case "READY": self = .ready
            case "ERROR": self = .error
            case "CANCELED": self = .canceled
            default: self = .queued
            }
        }

        var isUnderway: Bool { self == .queued || self == .building }
    }

    let id: String
    let project: String
    /// Without the scheme.
    let url: String
    let state: State
    let isProduction: Bool
    let created: Date
    let buildingAt: Date?
    let readyAt: Date?
    let branch: String?
    let commitMessage: String?
    let commitURL: URL?
    let pullRequest: Int?
    let inspectorURL: URL?
    /// The team it belongs to; `nil` for a personal account.
    let teamID: String?

    /// When the build started, or else when it was made.
    var started: Date { buildingAt ?? created }

    /// How long the build took, once it ended.
    var duration: TimeInterval? {
        guard let readyAt, !state.isUnderway else { return nil }
        return max(0, readyAt.timeIntervalSince(started))
    }

    var environment: String {
        isProduction ? String(localized: "Production") : String(localized: "Preview")
    }
}

enum VercelParser {
    private struct List: Decodable {
        let deployments: [Item]
    }

    private struct Item: Decodable {
        struct Meta: Decodable {
            let githubCommitRef: String?
            let githubCommitMessage: String?
            let githubCommitSha: String?
            let githubOrg: String?
            let githubRepo: String?
            let githubPrId: String?
            let gitlabCommitRef: String?
            let gitlabCommitMessage: String?
            let bitbucketCommitRef: String?
            let bitbucketCommitMessage: String?
        }

        let uid: String
        let name: String
        let url: String?
        let state: String?
        let readyState: String?
        let target: String?
        let created: Double?
        let createdAt: Double?
        let buildingAt: Double?
        let ready: Double?
        let inspectorUrl: String?
        let meta: Meta?
    }

    /// `GET /v6/deployments`.
    static func deployments(_ data: Data, teamID: String?) throws -> [VercelDeployment] {
        try JSONDecoder().decode(List.self, from: data).deployments.map { item in
            let meta = item.meta
            var commitURL: URL?
            if let org = meta?.githubOrg, let repo = meta?.githubRepo, let sha = meta?.githubCommitSha {
                commitURL = URL(string: "https://github.com/\(org)/\(repo)/commit/\(sha)")
            }
            func date(_ milliseconds: Double?) -> Date? { milliseconds.map { Date(timeIntervalSince1970: $0 / 1000) } }
            return VercelDeployment(
                id: item.uid,
                project: item.name,
                url: item.url ?? "",
                state: .init(vercel: item.state ?? item.readyState ?? ""),
                isProduction: item.target == "production",
                created: date(item.created ?? item.createdAt) ?? Date(),
                buildingAt: date(item.buildingAt),
                readyAt: date(item.ready),
                branch: meta?.githubCommitRef ?? meta?.gitlabCommitRef ?? meta?.bitbucketCommitRef,
                commitMessage: (meta?.githubCommitMessage ?? meta?.gitlabCommitMessage ?? meta?.bitbucketCommitMessage)?
                    .split(whereSeparator: \.isNewline).first.map(String.init),
                commitURL: commitURL,
                pullRequest: meta?.githubPrId.flatMap(Int.init),
                inspectorURL: item.inspectorUrl.flatMap(URL.init(string:)),
                teamID: teamID)
        }
    }

    private struct UserAnswer: Decodable {
        struct User: Decodable {
            let username: String?
            let name: String?
        }

        let user: User
    }

    /// `GET /v2/user`: the name to show.
    static func username(_ data: Data) throws -> String {
        let user = try JSONDecoder().decode(UserAnswer.self, from: data).user
        return user.username ?? user.name ?? ""
    }

    private struct Teams: Decodable {
        struct Team: Decodable { let id: String }
        let teams: [Team]
    }

    /// `GET /v2/teams`.
    static func teams(_ data: Data) throws -> [String] {
        try JSONDecoder().decode(Teams.self, from: data).teams.map(\.id)
    }

    private struct Event: Decodable {
        struct Payload: Decodable {
            let text: String?
        }

        let type: String?
        let created: Double?
        let text: String?
        let payload: Payload?
    }

    /// `GET /v3/deployments/{id}/events`: the build's output lines, oldest first.
    static func buildLog(_ data: Data) throws -> [String] {
        let events = try JSONDecoder().decode([Event].self, from: data)
        return
            events
            .filter { ["stdout", "stderr", "command", "fatal"].contains($0.type ?? "stdout") }
            .sorted { ($0.created ?? 0) < ($1.created ?? 0) }
            .flatMap { event in
                (event.payload?.text ?? event.text ?? "").split(whereSeparator: \.isNewline).map(String.init)
            }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The newest deployment of each project: what's under way first, then failures, then the
    /// rest; newest first within each.
    static func latestPerProject(_ deployments: [VercelDeployment]) -> [VercelDeployment] {
        var latest: [String: VercelDeployment] = [:]
        for deployment in deployments where deployment.created > (latest[deployment.project]?.created ?? .distantPast) {
            latest[deployment.project] = deployment
        }
        func rank(_ deployment: VercelDeployment) -> Int {
            if deployment.state.isUnderway { return 0 }
            return deployment.state == .error ? 1 : 2
        }
        return latest.values.sorted {
            rank($0) != rank($1) ? rank($0) < rank($1) : $0.created > $1.created
        }
    }
}

/// What the closed notch may show about Vercel (board 17.3).
enum VercelCompact: Equatable, Sendable {
    /// Until you open the tab.
    case failed
    /// For ten seconds after a production deploy went live.
    case live
    /// The oldest build going, with its start for the timer.
    case building(since: Date)
}

/// Something that just happened.
enum VercelChange: Equatable, Sendable {
    case failed(VercelDeployment)
    case live(VercelDeployment)
}

/// Compares each answer with the last one. Free of clocks: the store passes the time in.
struct VercelWatch: Equatable, Sendable {
    /// The last state seen of each deployment.
    private(set) var states: [String: VercelDeployment.State] = [:]
    /// Failures you have looked at (saved, so a restart doesn't bring them back).
    var seenFailures: Set<String> = []
    /// Production deploys that went live, until when they show.
    private(set) var liveUntil: [String: Date] = [:]
    private(set) var latest: [VercelDeployment] = []
    private var hasRun = false
    /// When the first answer came. A deploy first seen later but made before this (a team that
    /// didn't answer the first time) is old news too.
    private var since: Date?

    static let liveFor: TimeInterval = 10
    /// How many deployments are remembered before the ones no longer listed are forgotten.
    static let memory = 500

    init(seenFailures: Set<String> = []) {
        self.seenFailures = seenFailures
    }

    /// Takes a new answer. The first one only sets the scene: nothing that already happened
    /// peeks or counts as new.
    mutating func update(with deployments: [VercelDeployment], now: Date) -> [VercelChange] {
        latest = VercelParser.latestPerProject(deployments)
        var changes: [VercelChange] = []
        for deployment in deployments {
            let before = states[deployment.id]
            states[deployment.id] = deployment.state
            guard hasRun, before != deployment.state else { continue }
            if before == nil, let since, deployment.created < since {
                if deployment.state == .error { seenFailures.insert(deployment.id) }
                continue
            }
            switch deployment.state {
            case .error where !seenFailures.contains(deployment.id) && isLatest(deployment):
                changes.append(.failed(deployment))
            case .ready where deployment.isProduction && (before?.isUnderway ?? true) && isLatest(deployment):
                liveUntil[deployment.id] = now.addingTimeInterval(Self.liveFor)
                changes.append(.live(deployment))
            default:
                break
            }
        }
        if !hasRun {
            seenFailures.formUnion(deployments.filter { $0.state == .error }.map(\.id))
            hasRun = true
            since = now
        }
        // A deploy can drop out of one answer (a team that didn't answer) and come back: keep
        // what is known about it, and only trim once the memory gets long.
        let ids = Set(deployments.map(\.id))
        if states.count > Self.memory { states = states.filter { ids.contains($0.key) } }
        if seenFailures.count > Self.memory { seenFailures = seenFailures.filter { ids.contains($0) } }
        liveUntil = liveUntil.filter { $0.value > now }
        return changes
    }

    private func isLatest(_ deployment: VercelDeployment) -> Bool {
        latest.contains { $0.id == deployment.id }
    }

    /// You opened the tab.
    mutating func acknowledge() {
        seenFailures.formUnion(latest.filter { $0.state == .error }.map(\.id))
    }

    mutating func expireLive(now: Date) {
        liveUntil = liveUntil.filter { $0.value > now }
    }

    /// Most important first.
    func compacts(now: Date) -> [VercelCompact] {
        var result: [VercelCompact] = []
        if latest.contains(where: { $0.state == .error && !seenFailures.contains($0.id) }) { result.append(.failed) }
        if liveUntil.values.contains(where: { $0 > now }) { result.append(.live) }
        if let oldest = latest.filter({ $0.state == .building }).map(\.started).min() {
            result.append(.building(since: oldest))
        }
        return result
    }

    /// How often to ask: often while something builds, calmly otherwise.
    var interval: TimeInterval { latest.contains { $0.state.isUnderway } ? 5 : 60 }
}
