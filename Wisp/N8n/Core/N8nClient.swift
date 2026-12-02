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

    /// The newest runs, newest first.
    func executions() async throws -> [N8nExecution] {
        try N8nParser.executions(try await requester.get(url("/executions?limit=100")))
            .sorted { $0.started > $1.started }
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
