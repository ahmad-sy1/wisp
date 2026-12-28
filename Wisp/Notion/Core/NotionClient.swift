import Foundation

/// Notion's API with an internal integration secret. Only reads: `GET` and the search
/// endpoint, which Notion only offers as `POST`. wisp never changes a page.
struct NotionClient: Sendable {
    let key: String
    let transport: HTTPTransport

    private static let base = "https://api.notion.com/v1"
    static let maxPages = 3

    private var requester: KeyedRequester {
        KeyedRequester(headers: ["Authorization": "Bearer \(key)", "Notion-Version": "2022-06-28"], transport: transport)
    }

    /// The workspace the secret belongs to; also checks that it works.
    func workspace() async throws -> String? {
        try NotionParser.workspace(try await requester.get(url("/users/me")))
    }

    /// Pages edited since `start`, newest first: Notion sorts the search by last edit. `isCut`
    /// says there were more than `maxPages` answers hold.
    func pages(editedSince start: Date) async throws -> (pages: [NotionDocument], isCut: Bool) {
        var all: [NotionDocument] = []
        var cursor: String?
        for _ in 0..<Self.maxPages {
            var body: [String: Any] = [
                "filter": ["property": "object", "value": "page"],
                "sort": ["direction": "descending", "timestamp": "last_edited_time"],
                "page_size": 25,
            ]
            if let cursor { body["start_cursor"] = cursor }
            let data = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
            let page = try NotionParser.search(try await requester.search(url("/search"), body: data))
            all += page.pages
            guard let next = page.nextCursor, let last = page.pages.last, last.edited >= start else {
                return (all, false)
            }
            cursor = next
        }
        return (all, true)
    }

    /// A person's name, when the integration may read user information.
    func userName(_ id: String) async -> String? {
        guard let data = try? await requester.get(url("/users/\(id)")) else { return nil }
        return try? NotionParser.userName(data)
    }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: Self.base + path) else { throw KeyedServiceError.unreachable }
        return url
    }
}

enum NotionLinks {
    static let integrations = "https://www.notion.so/profile/integrations"
}
