import AppKit
import Combine

/// Notion pages edited today, read with an internal integration secret from the Keychain.
/// Asked only while the tab or the Home tile shows (every minute): Notion has no closed-notch
/// status (board 22), so with the notch closed it never asks.
@MainActor
final class NotionStore: ObservableObject {
    static let shared = NotionStore()

    @Published private(set) var status: KeyedServiceStatus = .notConnected
    @Published private(set) var workspace: String?
    /// `nil` until Notion answered once.
    @Published private(set) var pages: [NotionDocument]?
    /// More pages were edited today than wisp reads: the count shows as *75+*.
    @Published private(set) var isCut = false
    @Published private(set) var lastSync: Date?
    /// People's names by user ID, when the integration may read them.
    @Published private(set) var names: [String: String] = [:]

    var hasKey: Bool { status.hasKey }

    func editedToday(now: Date = Date()) -> [NotionDocument] { NotionToday.edited(pages ?? [], now: now) }

    private let transport = URLSessionTransport()
    private var client: NotionClient?
    private lazy var poller = KeyedPoller { [weak self] in await self?.sync() }
    /// User IDs whose name was asked for, found or not.
    private var asked: Set<String> = []
    private var subscriptions: Set<AnyCancellable> = []

    private enum Key {
        static let key = "notion-key"
        static let workspace = "notionWorkspace"
        static let rejectedSince = "notionRejectedSince"
        static let tabPlaced = "notionTabPlaced"
    }

    func start() {
        poller.start()
        guard let key = Keychain.get(Key.key) else { return }
        client = NotionClient(key: key, transport: transport)
        workspace = UserDefaults.standard.string(forKey: Key.workspace)
        if let since = UserDefaults.standard.object(forKey: Key.rejectedSince) as? Date {
            status = .rejected(since: since)
            return
        }
        // Accepted before: connected until Notion says otherwise.
        status = .connected
        poller.setHasKey(true)
    }

    // MARK: - Key

    /// *Test* in Settings: checks what was typed (or the stored secret) and stores a new one that works.
    func test(_ typed: String) async -> KeyTestResult {
        let key = typed.isEmpty ? (Keychain.get(Key.key) ?? "") : typed
        let candidate = NotionClient(key: key, transport: transport)
        let space: String?
        do {
            space = try await candidate.workspace()
        } catch KeyedServiceError.rejected {
            return .failed(String(localized: "Notion refused this secret. Copy the internal integration secret again."))
        } catch {
            return .failed(String(localized: "Couldn't reach Notion. Check your connection and try again."))
        }
        if !typed.isEmpty || status != .connected { store(key, workspace: space) }
        return .works(space.map { String(localized: "The key works · \($0)") } ?? String(localized: "The key works"))
    }

    private func store(_ key: String, workspace space: String?) {
        let first = !hasKey
        Keychain.set(key, for: Key.key)
        UserDefaults.standard.removeObject(forKey: Key.rejectedSince)
        UserDefaults.standard.set(space, forKey: Key.workspace)
        client = NotionClient(key: key, transport: transport)
        workspace = space
        if first {
            pages = nil
            names = [:]
            asked = []
            placeTabOnce()
        }
        // *Test* just proved the secret works.
        status = .connected
        poller.setHasKey(true)
        poller.askNow()
    }

    func disconnect() {
        client = nil
        Keychain.remove(Key.key)
        for key in [Key.workspace, Key.rejectedSince] { UserDefaults.standard.removeObject(forKey: key) }
        status = .notConnected
        workspace = nil
        pages = nil
        isCut = false
        names = [:]
        asked = []
        lastSync = nil
        poller.setHasKey(false)
    }

    // MARK: - Asking

    func setVisible(_ visible: Bool, by watcher: String) { poller.setVisible(visible, by: watcher) }

    func refresh() { poller.askNow() }

    private func sync() async {
        guard let client else { return }
        do {
            let (list, cut) = try await client.pages(editedSince: Calendar.current.startOfDay(for: Date()))
            guard self.client?.key == client.key else { return }
            status = .connected
            lastSync = Date()
            pages = list
            isCut = cut
            // Who edited: only for today's pages, each person once.
            // A name Notion won't give (no user-information capability) is asked once, not every minute.
            for id in Set(NotionToday.edited(list, now: Date()).compactMap(\.editedBy)) where !asked.contains(id) {
                asked.insert(id)
                if let name = await client.userName(id) { names[id] = name }
            }
        } catch KeyedServiceError.rejected {
            guard self.client?.key == client.key else { return }
            let since = Date()
            UserDefaults.standard.set(since, forKey: Key.rejectedSince)
            status = .rejected(since: since)
            poller.setHasKey(false)
        } catch {
            // Offline or Notion is down: keep what shows and try again later.
        }
    }

    func open(_ page: NotionDocument) {
        if let url = page.url { NSWorkspace.shared.open(url) }
    }

    // MARK: - The rest of wisp

    /// The tab exists once Notion is added or has a secret, switched off the first time.
    func attach(to notch: NotchController) {
        let prefs = Preferences.shared
        $status.map(\.hasKey)
            .combineLatest(prefs.$addedIntegrations.map { $0.contains(.notion) })
            .map { $0 || $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { available in
                if available { prefs.unavailableTabs.remove(.notion) } else { prefs.unavailableTabs.insert(.notion) }
            }
            .store(in: &subscriptions)
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "notionDemo") {
                startDemo()
                return
            }
            // `WISP_NOTION_KEY=… wisp`: a live test with a secret that stays in memory, never in the Keychain.
            if let key = ProcessInfo.processInfo.environment["WISP_NOTION_KEY"], !key.isEmpty {
                poller.start()
                client = NotionClient(key: key, transport: transport)
                status = .connected
                prefs.unavailableTabs.remove(.notion)
                poller.setHasKey(true)
                return
            }
        #endif
        start()
    }

    private func placeTabOnce() {
        guard !UserDefaults.standard.bool(forKey: Key.tabPlaced) else { return }
        UserDefaults.standard.set(true, forKey: Key.tabPlaced)
        let prefs = Preferences.shared
        prefs.placeTab(.notion, after: .vercel)
        prefs.setTab(.notion, shown: false)
    }

    #if DEBUG
        /// `-notionDemo YES`: board 20's page, without a secret.
        func startDemo() {
            status = .connected
            workspace = "Workspace"
            lastSync = Date()
            pages = [
                NotionDocument(
                    id: "p1", title: "wisp – integraties test", edited: Date().addingTimeInterval(-600), editedBy: "u1",
                    parent: .workspace, url: nil)
            ]
            names = ["u1": "Ahmad"]
            Preferences.shared.unavailableTabs.remove(.notion)
        }
    #endif
}
