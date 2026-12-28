import Foundation

/// n8n's public API on your own server (often this Mac). Only GET requests: wisp never runs,
/// changes or deletes a workflow.
struct N8nClient: Sendable {
    let server: URL
    let key: String
    let transport: HTTPTransport

    private var requester: KeyedRequester {
        KeyedRequester(headers: ["X-N8N-API-KEY": key], transport: transport)
    }

    /// The workflows; also checks that the key works.
    func workflows() async throws -> [N8nWorkflow] {
        try N8nParser.workflows(try await requester.get(url("/workflows?limit=100")))
    }

    static let maxPages = 5

    /// The newest runs, newest first, back to `since` (today's midnight), up to `maxPages` of 100.
    /// `isCut` says there were more.
    func executions(since start: Date = .distantFuture) async throws -> (runs: [N8nExecution], isCut: Bool) {
        var all: [N8nExecution] = []
        var cursor: String?
        for _ in 0..<Self.maxPages {
            let path = "/executions?limit=100" + (cursor.map { "&cursor=\($0)" } ?? "")
            let page = try N8nParser.executionPage(try await requester.get(url(path)))
            all += page.executions
            guard let next = page.nextCursor, let oldest = page.executions.map(\.started).min(), oldest >= start else {
                return (all.sorted { $0.started > $1.started }, false)
            }
            cursor = next
        }
        return (all.sorted { $0.started > $1.started }, true)
    }

    /// Why a run failed, from its data.
    func failure(of execution: N8nExecution) async throws -> N8nFailure? {
        try N8nParser.failure(try await requester.get(url("/executions/\(execution.id)?includeData=true")))
    }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: server.absoluteString + "/api/v1" + path) else { throw KeyedServiceError.unreachable }
        return url
    }
}
