import XCTest

@MainActor
final class SettledSwitchTests: XCTestCase {
    private var wanted = false
    private var calls: [String] = []
    private var startWorks = true
    private var duringStop: () -> Void = {}
    private var duringStart: () -> Void = {}
    private let toggle = SettledSwitch()

    private func settle(restart: Bool = false) {
        toggle.settle(
            restart: restart, wanted: { self.wanted },
            start: {
                self.calls.append("start")
                self.duringStart()
                return self.startWorks
            },
            stop: {
                self.calls.append("stop")
                self.duringStop()
            })
    }

    /// The bug of #57: the Music tab appears while the closed notch's spectrum is stopping.
    func testAskedForWhileStoppingStartsAgain() {
        wanted = true
        settle()
        duringStop = {
            self.wanted = true
            self.settle()
        }
        wanted = false
        settle()
        XCTAssertTrue(toggle.isOn)
        XCTAssertEqual(calls, ["start", "stop", "start"])
    }

    func testNoLongerWantedWhileStartingStops() {
        duringStart = {
            self.wanted = false
            self.settle()
        }
        wanted = true
        settle()
        XCTAssertFalse(toggle.isOn)
        XCTAssertEqual(calls, ["start", "stop"])
    }

    func testRestartsForAnotherSourceOnlyWhenOn() {
        settle(restart: true)
        XCTAssertEqual(calls, [])
        wanted = true
        settle()
        settle()
        settle(restart: true)
        XCTAssertEqual(calls, ["start", "stop", "start"])
    }

    func testAFailedStartIsTriedAgainOnTheNextCallOnly() {
        startWorks = false
        wanted = true
        settle()
        XCTAssertEqual(calls, ["start"])
        startWorks = true
        settle()
        XCTAssertTrue(toggle.isOn)
        XCTAssertEqual(calls, ["start", "start"])
    }
}
