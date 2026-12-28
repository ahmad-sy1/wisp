import Foundation

struct N8nWorkflow: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let isActive: Bool
}

/// One run of a workflow.
struct N8nExecution: Identifiable, Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case success, failed, running, waiting, canceled

        init(_ text: String?) {
            switch text {
            case "success": self = .success
            case "error", "crashed": self = .failed
            case "running", "new": self = .running
            case "waiting": self = .waiting
            default: self = .canceled
            }
        }
    }

    let id: String
    let workflowID: String
    let status: Status
    /// "manual", "trigger", "webhook"…
    let mode: String
    let started: Date
}

/// Why a run failed: "Error in Fout: test fout".
struct N8nFailure: Equatable, Sendable {
    let node: String?
    let message: String
}

/// A workflow with its newest run, for the tab (board 21).
struct N8nRow: Identifiable, Equatable, Sendable {
    let workflow: N8nWorkflow
    let last: N8nExecution

    var id: String { workflow.id }
}

/// Today's runs, for the tab and the Home tile.
struct N8nSummary: Equatable, Sendable {
    let runs: Int
    let failed: Int
    let lastRun: Date?
    /// Workflows by their newest run, newest first.
    let rows: [N8nRow]

    init(workflows: [N8nWorkflow], executions: [N8nExecution], now: Date, calendar: Calendar = .current) {
        let midnight = calendar.startOfDay(for: now)
        let today = executions.filter { $0.started >= midnight }
        runs = today.count
        failed = today.filter { $0.status == .failed }.count
        lastRun = today.map(\.started).max()
        let byWorkflow = Dictionary(grouping: executions, by: \.workflowID).compactMapValues {
            $0.max { $0.started < $1.started }
        }
        rows = workflows.compactMap { workflow in byWorkflow[workflow.id].map { N8nRow(workflow: workflow, last: $0) } }
            .sorted { $0.last.started > $1.last.started }
    }
}

/// Which failed runs are new since you looked. The first answer after connecting counts as seen.
struct N8nWatch: Equatable, Sendable {
    var seen: Set<String>?

    mutating func newFailures(in executions: [N8nExecution]) -> [N8nExecution] {
        let failed = executions.filter { $0.status == .failed }
        guard let seen else {
            self.seen = Set(failed.map(\.id))
            return []
        }
        return failed.filter { !seen.contains($0.id) }
    }

    /// You looked: every failure in `executions` is seen. IDs that left the list are forgotten.
    mutating func acknowledge(_ executions: [N8nExecution]) {
        let current = Set(executions.map(\.id))
        seen = (seen ?? []).intersection(current).union(executions.filter { $0.status == .failed }.map(\.id))
    }
}

enum N8nServer {
    /// "localhost:5678" or "n8n.example.com" from what you typed; `nil` when it isn't a web address.
    static func normalized(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if text.hasSuffix("/api/v1") { text.removeLast("/api/v1".count) }
        if !text.contains("://") { text = "http://" + text }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            url.host != nil
        else { return nil }
        return url
    }

    /// What the tab bar shows: "localhost:5678".
    static func label(_ url: URL) -> String {
        (url.host ?? "") + (url.port.map { ":\($0)" } ?? "") + (url.path.isEmpty || url.path == "/" ? "" : url.path)
    }
}

enum N8nParser {
    private struct Workflows: Decodable {
        struct Workflow: Decodable {
            let id: String
            let name: String
            let active: Bool?
            let isArchived: Bool?
        }
        let data: [Workflow]
    }

    private struct Executions: Decodable {
        struct Execution: Decodable {
            let id: String
            let workflowId: String
            let status: String?
            let mode: String?
            let startedAt: String?
            let createdAt: String?
        }
        let data: [Execution]
        let nextCursor: String?
    }

    private struct Detail: Decodable {
        struct Run: Decodable {
            struct Result: Decodable {
                struct Failure: Decodable {
                    let message: String?
                }
                let error: Failure?
                let lastNodeExecuted: String?
            }
            let resultData: Result?
        }
        let data: Run?
    }

    static func workflows(_ data: Data) throws -> [N8nWorkflow] {
        try JSONDecoder().decode(Workflows.self, from: data).data
            .filter { $0.isArchived != true }
            .map { N8nWorkflow(id: $0.id, name: $0.name, isActive: $0.active ?? false) }
    }

    static func executions(_ data: Data) throws -> [N8nExecution] {
        try executionPage(data).executions
    }

    static func executionPage(_ data: Data) throws -> (executions: [N8nExecution], nextCursor: String?) {
        let wire = try JSONDecoder().decode(Executions.self, from: data)
        let executions = wire.data.compactMap { execution -> N8nExecution? in
            guard let started = KeyedDate.parse(execution.startedAt ?? execution.createdAt) else { return nil }
            return N8nExecution(
                id: execution.id, workflowID: execution.workflowId, status: N8nExecution.Status(execution.status),
                mode: execution.mode ?? "", started: started)
        }
        return (executions, wire.nextCursor)
    }

    static func failure(_ data: Data) throws -> N8nFailure? {
        let result = try JSONDecoder().decode(Detail.self, from: data).data?.resultData
        guard let message = result?.error?.message else { return nil }
        // "test fout [line 1]" → "test fout": the line belongs to the Code node's editor.
        let clean = message.replacingOccurrences(of: #"\s*\[line \d+\]$"#, with: "", options: .regularExpression)
        return N8nFailure(node: result?.lastNodeExecuted, message: clean)
    }
}

enum N8nWords {
    /// "Succeeded · manual", "Error in Fout: test fout", "Running".
    static func detail(_ run: N8nExecution, failure: N8nFailure?) -> String {
        switch run.status {
        case .success: return run.mode.isEmpty ? String(localized: "Succeeded") : String(localized: "Succeeded · \(run.mode)")
        case .failed:
            guard let failure else { return String(localized: "Failed") }
            return failure.node.map { String(localized: "Error in \($0): \(failure.message)") } ?? failure.message
        case .running: return String(localized: "Running")
        case .waiting: return String(localized: "Waiting")
        case .canceled: return String(localized: "Canceled")
        }
    }
}
