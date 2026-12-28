import Foundation

/// Adds wisp's hooks to `~/.claude/settings.json`, and takes them out again.
///
/// Never overwrites blindly: `plan()` and `removalPlan()` build the new file and a readable list of
/// changes; nothing is written until the user confirms and `apply()` runs, which
/// first saves a dated backup next to the original.
enum HookInstaller {
    static let events: [(name: String, timeout: Int)] = [
        ("SessionStart", 10), ("UserPromptSubmit", 10),
        ("PreToolUse", 10), ("PostToolUse", 10), ("PostToolUseFailure", 10),
        ("Notification", 10), ("PermissionRequest", 120),
        ("Stop", 10), ("StopFailure", 10), ("SessionEnd", 10),
    ]

    enum Status: Equatable { case notInstalled, installed, otherPath, noHelper }

    struct Change: Identifiable {
        enum Kind { case add, remove }
        let id = UUID()
        let kind: Kind
        let event: String
        let command: String
    }

    struct Plan {
        let settingsURL: URL
        let backupURL: URL
        /// The file the changes were worked out from; `nil` when there was none.
        let original: Data?
        let updated: Data
        let changes: [Change]
    }

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// The helper inside this app bundle (Contents/MacOS/wisp-hook).
    static var helperPath: String? {
        Bundle.main.url(forAuxiliaryExecutable: "wisp-hook")?.path
    }

    static var command: String? { helperPath.map { "\"\($0)\"" } }

    static func isWisp(_ command: String) -> Bool { command.contains("wisp-hook") }

    static func status(at url: URL = settingsURL, command: String? = command) -> Status {
        guard let command else { return .noHelper }
        let commands = existingCommands(in: (try? readSettings(url)) ?? [:]).filter { isWisp($0.command) }
        if commands.isEmpty { return .notInstalled }
        let all = Set(commands.map(\.command))
        let complete = Set(commands.map(\.event)) == Set(events.map(\.name))
        return all == [command] && complete ? .installed : .otherPath
    }

    /// Whether any wisp hook is in the file, from this copy of wisp or another.
    static func hasHooks(at url: URL = settingsURL) -> Bool {
        existingCommands(in: (try? readSettings(url)) ?? [:]).contains { isWisp($0.command) }
    }

    static func plan(at url: URL = settingsURL, command: String? = command) throws -> Plan {
        guard let command else { throw InstallError.noHelper }
        let original = try? Data(contentsOf: url)
        var settings = try readSettings(url)
        let before = existingCommands(in: settings)

        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        dropWisp(from: &hooks)
        for (event, timeout) in events {
            var groups = hooks[event] as? [[String: Any]] ?? []
            groups.append(["hooks": [["type": "command", "command": command, "timeout": timeout]]])
            hooks[event] = groups
        }
        settings["hooks"] = hooks
        return try makePlan(at: url, original: original, settings: settings, before: before)
    }

    /// Takes every wisp hook out, also those of another copy of wisp, and leaves the rest.
    /// Needs no helper, so it still works when `wisp-hook` is missing.
    static func removalPlan(at url: URL = settingsURL) throws -> Plan {
        let original = try? Data(contentsOf: url)
        var settings = try readSettings(url)
        let before = existingCommands(in: settings)
        if var hooks = settings["hooks"] as? [String: Any], before.contains(where: { isWisp($0.command) }) {
            dropWisp(from: &hooks)
            settings["hooks"] = hooks.isEmpty ? nil : hooks
        }
        return try makePlan(at: url, original: original, settings: settings, before: before)
    }

    private static func makePlan(at url: URL, original: Data?, settings: [String: Any], before: [Entry]) throws -> Plan {
        let changes = diff(before: before, after: existingCommands(in: settings))
        let data = try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let folder = url.deletingLastPathComponent()
        var backup = folder.appendingPathComponent("settings.json.wisp-backup-\(stamp)")
        // Two changes within a second each keep their own backup.
        var copy = 2
        while FileManager.default.fileExists(atPath: backup.path) {
            backup = folder.appendingPathComponent("settings.json.wisp-backup-\(stamp)-\(copy)")
            copy += 1
        }
        return Plan(settingsURL: url, backupURL: backup, original: original, updated: data, changes: changes)
    }

    static func apply(_ plan: Plan) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: plan.settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Changed while the sheet was open: writing the plan would undo that change.
        guard (try? Data(contentsOf: plan.settingsURL)) == plan.original else { throw InstallError.changed }
        // A link (into a dotfiles folder) stays a link: read and write the file it points to.
        let file = plan.settingsURL.resolvingSymlinksInPath()
        if fm.fileExists(atPath: file.path) {
            try fm.copyItem(at: file, to: plan.backupURL)
        }
        var data = plan.updated
        data.append(0x0A)
        try data.write(to: file, options: .atomic)
    }

    enum InstallError: LocalizedError {
        case noHelper, unreadable, changed

        var errorDescription: String? {
            switch self {
            case .noHelper: String(localized: "wisp-hook is missing from the app.")
            case .unreadable: String(localized: "~/.claude/settings.json is not valid JSON; nothing was changed.")
            case .changed: String(localized: "~/.claude/settings.json changed in the meantime; nothing was written. Try again.")
            }
        }
    }

    // MARK: - Helpers

    /// Removes wisp's own entries, and the groups and events that only held those.
    private static func dropWisp(from hooks: inout [String: Any]) {
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { group in
                let entries = group["hooks"] as? [[String: Any]] ?? []
                let others = entries.filter { !isWisp($0["command"] as? String ?? "") }
                if others.count == entries.count { return group }
                guard !others.isEmpty else { return nil }
                var group = group
                group["hooks"] = others
                return group
            }
            if kept.isEmpty, !groups.isEmpty {
                hooks[event] = nil
            } else {
                hooks[event] = kept
            }
        }
    }

    private static func readSettings(_ url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        if data.isEmpty { return [:] }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InstallError.unreadable
        }
        return json
    }

    private struct Entry: Hashable {
        let event: String
        let command: String
    }

    private static func existingCommands(in settings: [String: Any]) -> [Entry] {
        let hooks = settings["hooks"] as? [String: Any] ?? [:]
        return hooks.flatMap { event, value -> [Entry] in
            (value as? [[String: Any]] ?? []).flatMap { group in
                (group["hooks"] as? [[String: Any]] ?? []).compactMap { entry in
                    (entry["command"] as? String).map { Entry(event: event, command: $0) }
                }
            }
        }
    }

    private static func diff(before: [Entry], after: [Entry]) -> [Change] {
        let b = Set(before)
        let a = Set(after)
        let removed = b.subtracting(a).map { Change(kind: .remove, event: $0.event, command: $0.command) }
        let added = a.subtracting(b).map { Change(kind: .add, event: $0.event, command: $0.command) }
        return (removed + added).sorted { ($0.event, $0.kind == .add ? 1 : 0) < ($1.event, $1.kind == .add ? 1 : 0) }
    }
}
