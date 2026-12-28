import Foundation

/// Reads how each integration is doing from its own store.
@MainActor
enum IntegrationConnections {
    static func current(
        mail: MailStore = .shared, github: GitHubStore = .shared, departure: DepartureStore = .shared,
        whoop: WhoopStore = .shared
    ) -> [IntegrationID: IntegrationConnection] {
        var result: [IntegrationID: IntegrationConnection] = [:]
        var mailProblem: String?
        if case .failed(let message) = mail.status { mailProblem = message }
        result[.gmail] = .make(
            isStored: mail.isConfigured, isReady: mail.status == .connected, problem: mailProblem,
            detail: String(localized: "Connected · \(mail.address ?? "")"))

        var login = ""
        var githubReady = false
        var githubProblem: String?
        switch github.status {
        case .connected(let name):
            login = name
            githubReady = true
        case .failed(let message): githubProblem = message
        case .connecting, .disconnected: break
        }
        result[.github] = .make(
            isStored: github.status != .disconnected, isReady: githubReady, problem: githubProblem,
            detail: String(localized: "Connected · @\(login)"))

        if departure.hasNSKey { result[.ns] = .connected(String(localized: "Connected")) }

        var whoopProblem: String?
        if case .signedOut = whoop.status { whoopProblem = String(localized: "Signed out · reconnect") }
        result[.whoop] = .make(
            isStored: whoop.hasConnection, isReady: whoop.status == .connected, problem: whoopProblem,
            detail: whoop.firstName.map { String(localized: "Connected · \($0)") } ?? String(localized: "Connected"))
        // Docker needs nothing to connect: added is set up. Whether the engine runs is the tab's business.
        if Preferences.shared.addedIntegrations.contains(.docker) {
            let docker = DockerStore.shared
            let name = docker.source?.name ?? "Docker"
            result[.docker] =
                docker.engine == .running
                ? .connected(String(localized: "Connected · \(name)")) : .connected(String(localized: "\(name) · not running"))
        }
        let vercel = VercelStore.shared
        var vercelProblem: String?
        if case .signedOut = vercel.status { vercelProblem = String(localized: "Signed out · reconnect") }
        result[.vercel] = .make(
            isStored: vercel.hasConnection, isReady: vercel.status == .connected, problem: vercelProblem,
            detail: vercel.username.map { String(localized: "Connected · \($0)") } ?? String(localized: "Connected"))
        let stripe = StripeStore.shared
        var stripeProblem: String?
        if case .rejected = stripe.status { stripeProblem = String(localized: "Key refused · paste a new one") }
        result[.stripe] = .make(
            isStored: stripe.hasKey, isReady: stripe.status == .connected, problem: stripeProblem,
            detail: stripe.isTestMode ? String(localized: "Connected · test mode") : String(localized: "Connected"))
        let resendStore = ResendStore.shared
        var resendProblem: String?
        if case .rejected = resendStore.status { resendProblem = String(localized: "Key refused · paste a new one") }
        result[.resend] = .make(
            isStored: resendStore.hasKey, isReady: resendStore.status == .connected, problem: resendProblem,
            detail: String(localized: "Connected"))
        let calcomStore = CalcomStore.shared
        var calcomProblem: String?
        if case .rejected = calcomStore.status { calcomProblem = String(localized: "Key refused · paste a new one") }
        result[.calcom] = .make(
            isStored: calcomStore.hasKey, isReady: calcomStore.status == .connected, problem: calcomProblem,
            detail: String(localized: "Connected"))
        let notionStore = NotionStore.shared
        var notionProblem: String?
        if case .rejected = notionStore.status { notionProblem = String(localized: "Key refused · paste a new one") }
        result[.notion] = .make(
            isStored: notionStore.hasKey, isReady: notionStore.status == .connected, problem: notionProblem,
            detail: String(localized: "Connected"))
        #if DEBUG
            // `-pretendNotConnected '("ns")'` for snapshots of a row that still needs setting up.
            for name in UserDefaults.standard.stringArray(forKey: "pretendNotConnected") ?? [] {
                if let id = IntegrationID(rawValue: name) { result[id] = nil }
            }
        #endif
        return result
    }
}
