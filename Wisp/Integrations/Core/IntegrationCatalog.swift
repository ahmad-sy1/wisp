import Foundation

enum IntegrationID: String, Sendable {
    case gmail, github, ns, whoop, docker, vercel, stripe, resend, calcom, n8n
}

/// What a service said about credentials that were not stored yet.
enum CredentialCheck: Equatable, Sendable {
    case accepted, rejected, unreachable
}

enum IntegrationCategory: String, CaseIterable, Sendable {
    case productivity, developer, lifestyle, business

    var title: String {
        switch self {
        case .productivity: String(localized: "Productivity")
        case .developer: String(localized: "Developer")
        case .lifestyle: String(localized: "Lifestyle")
        case .business: String(localized: "Business")
        }
    }
}

/// One service in *Add integration* (board 10.3.1). Only services that work are listed.
struct IntegrationInfo: Identifiable, Equatable, Sendable {
    let id: IntegrationID
    let name: String
    /// At most three, in the service's own spelling.
    let letters: String
    let tint: UInt32
    let category: IntegrationCategory
    let summary: String
    let details: String
    /// Who the keys are sent to.
    let vendor: String
    let notchPreview: String
    let connectWith: String
    let setupMinutes: Int
    /// Extra words people search for.
    let keywords: [String]
    /// It has choices of its own, so it gets a page in the sidebar once connected.
    var hasOptions = false
}

enum IntegrationFilter: Hashable, Sendable {
    case all, added
    case category(IntegrationCategory)
}

struct IntegrationListing: Equatable, Sendable {
    var available: [IntegrationInfo]
    var added: [IntegrationInfo]

    var ordered: [IntegrationInfo] { available + added }
    var isEmpty: Bool { available.isEmpty && added.isEmpty }
}

enum IntegrationCatalog {
    static let all: [IntegrationInfo] = [
        IntegrationInfo(
            id: .ns, name: "NS", letters: "NS", tint: 0xFFC917, category: .lifestyle,
            summary: String(localized: "Train departures and delays"),
            details: String(
                localized:
                    "Feeds the departure assistant: your next train, platform and delays, timed to your next shift or lecture."),
            vendor: "NS",
            notchPreview: String(localized: "Next train 16:42 · platform 3 · on time"),
            connectWith: String(localized: "NS API key"), setupMinutes: 2,
            keywords: ["train", "trein", "spoor", "departure", "vertrek"]),
        IntegrationInfo(
            id: .gmail, name: "Gmail", letters: "G", tint: 0xFF6961, category: .productivity,
            summary: String(localized: "Inbox and new-mail alerts"),
            details: String(localized: "Your inbox, the unread count and new-mail alerts in your notch."),
            vendor: "Google",
            notchPreview: String(localized: "New mail · 2 unread"),
            connectWith: String(localized: "App password"), setupMinutes: 2,
            keywords: ["mail", "email", "e-mail", "inbox", "google"]),
        IntegrationInfo(
            id: .github, name: "GitHub", letters: "GH", tint: 0xFFFFFF, category: .developer,
            summary: String(localized: "Pull requests, checks and reviews"),
            details: String(localized: "Your pull requests, their checks and review requests, with a quiet signal in your notch."),
            vendor: "GitHub",
            notchPreview: String(localized: "CI 3/4 · review requested"),
            connectWith: String(localized: "GitHub CLI or token"), setupMinutes: 1,
            keywords: ["git", "code", "pull request", "pr", "ci", "review"], hasOptions: true),
        IntegrationInfo(
            id: .whoop, name: "WHOOP", letters: "W", tint: 0x44D7B6, category: .lifestyle,
            summary: String(localized: "Recovery, sleep and strain"),
            details: String(
                localized:
                    "Your recovery, last night's sleep and today's strain in their own tab. You sign in with your own WHOOP developer app."),
            vendor: "WHOOP",
            notchPreview: String(localized: "Recovery 68% · sleep 7h 12m"),
            connectWith: String(localized: "Your developer app"), setupMinutes: 5,
            keywords: ["health", "gezondheid", "sleep", "slaap", "recovery", "herstel", "strain", "fitness"]),
        IntegrationInfo(
            id: .docker, name: "Docker", letters: "D", tint: 0x2496ED, category: .developer,
            summary: String(localized: "Containers and Compose projects"),
            details: String(
                localized:
                    "Your Compose projects at a glance, a peek when a container crashes, and restart, logs and a shell one click away. Works with OrbStack, Docker Desktop, Colima and Rancher Desktop on this Mac."
            ),
            vendor: String(localized: "the Docker engine on this Mac"),
            notchPreview: String(localized: "api crashed · rihlah · exit 1"),
            connectWith: String(localized: "Nothing: wisp finds the engine"), setupMinutes: 1,
            keywords: ["container", "compose", "orbstack", "colima", "podman", "devops"], hasOptions: true),
        IntegrationInfo(
            id: .vercel, name: "Vercel", letters: "▲", tint: 0xFFFFFF, category: .developer,
            summary: String(localized: "Deploys, builds and failures"),
            details: String(
                localized:
                    "The latest deploy of each project, a timer while one builds, and a peek with the error when one fails. Redeploy from the notch."
            ),
            vendor: "Vercel",
            notchPreview: String(localized: "website failed · Production"),
            connectWith: String(localized: "Personal token"), setupMinutes: 1,
            keywords: ["deploy", "deployment", "hosting", "next.js", "nextjs", "preview", "build"]),
        IntegrationInfo(
            id: .stripe, name: "Stripe", letters: "S", tint: 0x635BFF, category: .business,
            summary: String(localized: "Revenue today and failed payments"),
            details: String(
                localized:
                    "Today's revenue, the latest payments and a red status on the closed notch when one fails. Read-only, with a restricted key."
            ),
            vendor: "Stripe",
            notchPreview: String(localized: "Stripe · $20.00 failed"),
            connectWith: String(localized: "Restricted key"), setupMinutes: 2,
            keywords: ["payments", "betalingen", "revenue", "omzet", "money", "geld", "charges"], hasOptions: true),
        IntegrationInfo(
            id: .resend, name: "Resend", letters: "R", tint: 0xFFFFFF, category: .developer,
            summary: String(localized: "Sent emails, delivered or bounced"),
            details: String(
                localized:
                    "The emails your app sent in the last 24 hours, whether each was delivered or bounced, and an orange status on the closed notch when one bounces. Read-only."
            ),
            vendor: "Resend",
            notchPreview: String(localized: "Bounce · 1"),
            connectWith: String(localized: "API key"), setupMinutes: 1,
            keywords: ["email", "mail", "e-mail", "transactional", "bounce", "delivery", "smtp"], hasOptions: true),
        IntegrationInfo(
            id: .calcom, name: "Cal.com", letters: "Cal", tint: 0xFFFFFF, category: .productivity,
            summary: String(localized: "Your next bookings, with Join"),
            details: String(
                localized:
                    "Your next bookings and who they're with, a Join key when there's a video link, and a countdown on the closed notch ten minutes before one starts. Read-only."
            ),
            vendor: "Cal.com",
            notchPreview: String(localized: "10 min · Join"),
            connectWith: String(localized: "API key"), setupMinutes: 1,
            keywords: ["calendar", "agenda", "booking", "boeking", "meeting", "afspraak", "scheduling", "calendly"], hasOptions: true),
        IntegrationInfo(
            id: .n8n, name: "n8n", letters: "n8n", tint: 0xEA4B71, category: .developer,
            summary: String(localized: "Workflows and failed runs"),
            details: String(
                localized:
                    "Your workflows with their last run, how many runs failed today and why, and a red status on the closed notch when one fails. Works with n8n on this Mac or your own server. Read-only."
            ),
            vendor: "n8n",
            notchPreview: String(localized: "n8n · Failed"),
            connectWith: String(localized: "API key and URL"), setupMinutes: 2,
            keywords: ["automation", "automatisering", "workflow", "zapier", "make", "self-hosted"], hasOptions: true),
    ]

    /// The chips to offer: everything, what's added, and each category that has a service.
    static func filters(of items: [IntegrationInfo] = all) -> [IntegrationFilter] {
        let categories = IntegrationCategory.allCases.filter { category in
            items.contains { $0.category == category }
        }
        return [.all, .added] + categories.map(IntegrationFilter.category)
    }

    static func count(of items: [IntegrationInfo] = all, added: Set<IntegrationID>, filter: IntegrationFilter) -> Int {
        items.filter { passes($0, added: added, filter: filter) }.count
    }

    static func listing(
        of items: [IntegrationInfo] = all,
        added: Set<IntegrationID>,
        filter: IntegrationFilter,
        query: String
    ) -> IntegrationListing {
        let shown = items.filter { passes($0, added: added, filter: filter) && matches($0, query: query) }
        return IntegrationListing(
            available: shown.filter { !added.contains($0.id) },
            added: shown.filter { added.contains($0.id) })
    }

    /// The service `offset` rows from `current`, stopping at both ends of the list.
    static func neighbour(of current: IntegrationID?, in items: [IntegrationInfo], offset: Int) -> IntegrationID? {
        guard !items.isEmpty else { return nil }
        guard let index = items.firstIndex(where: { $0.id == current }) else { return items[0].id }
        return items[min(max(index + offset, 0), items.count - 1)].id
    }

    private static func passes(_ item: IntegrationInfo, added: Set<IntegrationID>, filter: IntegrationFilter) -> Bool {
        switch filter {
        case .all: true
        case .added: added.contains(item.id)
        case .category(let category): item.category == category
        }
    }

    private static func matches(_ item: IntegrationInfo, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = [item.name, item.summary, item.details, item.category.title] + item.keywords
        return haystack.contains { $0.localizedStandardContains(query) }
    }
}
