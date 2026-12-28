import XCTest

/// Installing and removing hooks, always on a settings file in a temporary folder.
final class HookInstallerTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var file: URL { folder.appendingPathComponent("settings.json") }
    private let command = "\"/Applications/wisp.app/Contents/MacOS/wisp-hook\""

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-hooks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testRemovingUndoesInstalling() throws {
        try write(#"{"model":"opus","hooks":{"Stop":[{"matcher":"","hooks":[{"type":"command","command":"say done"}]}]}}"#)
        let original = try read()

        try HookInstaller.apply(HookInstaller.plan(at: file, command: command))
        XCTAssertEqual(HookInstaller.status(at: file, command: command), .installed)
        XCTAssertTrue(HookInstaller.hasHooks(at: file))

        let removal = try HookInstaller.removalPlan(at: file)
        XCTAssertEqual(removal.changes.count, HookInstaller.events.count)
        XCTAssertTrue(removal.changes.allSatisfy { $0.kind == .remove && $0.command == command })
        try HookInstaller.apply(removal)
        XCTAssertEqual(try read(), original)
        XCTAssertFalse(HookInstaller.hasHooks(at: file))
    }

    func testRemovingKeepsOtherHooksInTheSameGroup() throws {
        try write(
            #"{"hooks":{"Stop":[{"hooks":[{"command":"/old/wisp-hook"},{"command":"say done"}]}],"PreToolUse":[],"SessionEnd":[{"matcher":"x"}]}}"#
        )
        try HookInstaller.apply(HookInstaller.removalPlan(at: file))
        let expected: NSDictionary = [
            "hooks": ["Stop": [["hooks": [["command": "say done"]]]], "PreToolUse": [], "SessionEnd": [["matcher": "x"]]]
        ]
        XCTAssertEqual(try read(), expected)
    }

    func testRemovingTheOnlyHooksDropsTheHooksKey() throws {
        try write(#"{"model":"opus"}"#)
        try HookInstaller.apply(HookInstaller.plan(at: file, command: command))
        try HookInstaller.apply(HookInstaller.removalPlan(at: file))
        XCTAssertEqual(try read(), ["model": "opus"])
    }

    func testNothingToRemove() throws {
        XCTAssertTrue(try HookInstaller.removalPlan(at: file).changes.isEmpty)
        try write(#"{"hooks":{}}"#)
        XCTAssertTrue(try HookInstaller.removalPlan(at: file).changes.isEmpty)
        XCTAssertFalse(HookInstaller.hasHooks(at: file))
    }

    func testBacksUpBeforeRemoving() throws {
        try write(#"{"hooks":{"Stop":[{"hooks":[{"command":"wisp-hook"}]}]}}"#)
        let before = try Data(contentsOf: file)
        let plan = try HookInstaller.removalPlan(at: file)
        try HookInstaller.apply(plan)
        XCTAssertEqual(try Data(contentsOf: plan.backupURL), before)
    }

    func testRefusesWhenTheFileChangedSinceThePlan() throws {
        try write(#"{"hooks":{"Stop":[{"hooks":[{"command":"wisp-hook"}]}]}}"#)
        let plan = try HookInstaller.removalPlan(at: file)
        try write(#"{"model":"opus"}"#)
        XCTAssertThrowsError(try HookInstaller.apply(plan))
        XCTAssertEqual(try read(), ["model": "opus"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: plan.backupURL.path))
    }

    func testKeepsALinkedFileLinked() throws {
        let target = folder.appendingPathComponent("dotfiles.json")
        try Data(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"command":"wisp-hook"}]}]}}"#.utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        let plan = try HookInstaller.removalPlan(at: file)
        try HookInstaller.apply(plan)
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: file.path))
        XCTAssertFalse(HookInstaller.hasHooks(at: target))
        XCTAssertThrowsError(try FileManager.default.destinationOfSymbolicLink(atPath: plan.backupURL.path))
    }

    func testRefusesAFileThatIsNotJSON() throws {
        try write("{ not json")
        XCTAssertThrowsError(try HookInstaller.removalPlan(at: file))
    }

    private func write(_ text: String) throws { try Data(text.utf8).write(to: file) }

    private func read() throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
    }
}
