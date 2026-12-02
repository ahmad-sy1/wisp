import Foundation

/// A page shared with the wisp integration.
struct NotionDocument: Identifiable, Equatable, Sendable {
    enum Parent: Equatable, Sendable {
        case workspace, page, database, other
    }

    let id: String
    let title: String
    let edited: Date
    let editedBy: String?
    let parent: Parent
    let url: URL?
}

enum NotionToday {
    /// Pages edited since midnight, newest first.
    static func edited(_ pages: [NotionDocument], now: Date, calendar: Calendar = .current) -> [NotionDocument] {
        let midnight = calendar.startOfDay(for: now)
        return pages.filter { $0.edited >= midnight }.sorted { $0.edited > $1.edited }
    }
}

enum NotionParser {
    struct Page: Sendable {
        let pages: [NotionDocument]
        let nextCursor: String?
    }

    private struct Wire: Decodable {
        struct Result: Decodable {
            struct User: Decodable {
                let id: String?
            }
            struct Parent: Decodable {
                let type: String?
            }
            struct Property: Decodable {
                struct Text: Decodable {
                    let plain_text: String?
                }
                let type: String?
                let title: [Text]?
            }
            let object: String
            let id: String
            let last_edited_time: String
            let last_edited_by: User?
            let parent: Parent?
            let properties: [String: Property]?
            let url: String?
            let in_trash: Bool?
            let archived: Bool?
        }
        let results: [Result]
        let next_cursor: String?
        let has_more: Bool?
    }

    private struct User: Decodable {
        let name: String?
    }

    static func search(_ data: Data) throws -> Page {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        let pages = wire.results.compactMap { result -> NotionDocument? in
            guard result.object == "page", result.in_trash != true, result.archived != true,
                let edited = KeyedDate.parse(result.last_edited_time)
            else { return nil }
            let titleProperty = result.properties?.values.first { $0.type == "title" }
            let title = (titleProperty?.title ?? []).compactMap(\.plain_text).joined()
            let parent: NotionDocument.Parent =
                switch result.parent?.type {
                case "workspace": .workspace
                case "page_id", "block_id": .page
                case "database_id", "data_source_id": .database
                default: .other
                }
            return NotionDocument(
                id: result.id, title: title, edited: edited, editedBy: result.last_edited_by?.id, parent: parent,
                url: result.url.flatMap(URL.init(string:)))
        }
        return Page(pages: pages, nextCursor: wire.has_more == true ? wire.next_cursor : nil)
    }

    static func userName(_ data: Data) throws -> String? {
        try JSONDecoder().decode(User.self, from: data).name
    }

    /// The bot's workspace name from `/v1/users/me`.
    static func workspace(_ data: Data) throws -> String? {
        struct Me: Decodable {
            struct Bot: Decodable {
                let workspace_name: String?
            }
            let bot: Bot?
        }
        return try JSONDecoder().decode(Me.self, from: data).bot?.workspace_name
    }
}
