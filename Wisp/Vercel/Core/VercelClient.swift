import Foundation

enum VercelError: Error, Equatable {
    /// The token was refused (401, 403).
    case rejected
    case unreachable
}

/// Vercel's REST API with a personal token.
struct VercelClient: Sendable {
    let token: String
    let transport: HTTPTransport

    private static let base = "https://api.vercel.com"

    func username() async throws -> String {
        try VercelParser.username(try await get("/v2/user"))
    }

    /// The personal account's deployments and every team's, newest first.
    func deployments() async throws -> [VercelDeployment] {
        let teams = (try? VercelParser.teams(try await get("/v2/teams"))) ?? []
        var all = try VercelParser.deployments(try await get("/v6/deployments?limit=20"), teamID: nil)
        // A team the token can't read is skipped; only the account itself decides "signed out".
        for team in teams {
            if let data = try? await get("/v6/deployments?limit=20", team: team),
                let more = try? VercelParser.deployments(data, teamID: team)
            {
                all += more
            }
        }
        var seen = Set<String>()
        return all.filter { seen.insert($0.id).inserted }.sorted { $0.created > $1.created }
    }

    func buildLog(_ deployment: VercelDeployment) async throws -> [String] {
        try VercelParser.buildLog(
            try await get("/v3/deployments/\(deployment.id)/events?builds=1&direction=backward&limit=200", team: deployment.teamID))
    }

    /// A new deployment of the same source, to the same target.
    func redeploy(_ deployment: VercelDeployment) async throws {
        var body: [String: String] = ["name": deployment.project, "deploymentId": deployment.id]
        if deployment.isProduction { body["target"] = "production" }
        _ = try await send(
            "/v13/deployments?forceNew=1", team: deployment.teamID, method: "POST",
            body: try JSONSerialization.data(withJSONObject: body))
    }

    private func get(_ path: String, team: String? = nil) async throws -> Data {
        try await send(path, team: team, method: "GET", body: nil)
    }

    private func send(_ path: String, team: String?, method: String, body: Data?) async throws -> Data {
        var path = path
        if let team { path += (path.contains("?") ? "&" : "?") + "teamId=\(team)" }
        guard let url = URL(string: Self.base + path) else { throw VercelError.unreachable }
        var headers = ["Authorization": "Bearer \(token)", "Accept": "application/json"]
        if body != nil { headers["Content-Type"] = "application/json" }
        let response: HTTPResponse
        do {
            response = try await transport.send(HTTPRequest(url: url, method: method, headers: headers, body: body))
        } catch {
            throw VercelError.unreachable
        }
        switch response.status {
        case 200..<300: return response.body
        case 401, 403: throw VercelError.rejected
        default: throw VercelError.unreachable
        }
    }
}

enum VercelLinks {
    static let tokens = "https://vercel.com/account/settings/tokens"
    static let dashboard = "https://vercel.com/dashboard"
}
