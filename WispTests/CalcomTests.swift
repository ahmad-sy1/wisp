import XCTest

/// Trimmed to the fields wisp reads, after the documented v2 `GET /bookings` answer.
private let bookingList = """
    {"status":"success","data":[
     {"id":1,"uid":"u1","title":"15 Minuten afspraak tussen Ahmad Alasmi en Sam","status":"accepted",
      "start":"2026-12-02T09:00:00.000Z","end":"2026-12-02T09:15:00.000Z",
      "meetingUrl":"https://app.cal.com/video/u1","location":"https://app.cal.com/video/u1",
      "attendees":[{"name":"Sam"}],"hosts":[{"name":"Ahmad Alasmi"}]},
     {"id":2,"uid":"u2","title":"Intro between Ahmad and Kim","status":"accepted",
      "start":"2026-12-16T10:30:00.000Z","end":"2026-12-16T11:00:00.000Z","location":"Office, Utrecht","attendees":[]},
     {"id":3,"uid":"u3","title":"Gone","status":"cancelled","start":"2026-12-03T09:00:00Z","end":"2026-12-03T09:30:00Z"}
    ]}
    """

private func booking(_ id: String, in minutes: Double, from now: Date, video: Bool = true) -> CalcomBooking {
    let start = now.addingTimeInterval(minutes * 60)
    return CalcomBooking(
        id: id, title: id, start: start, end: start.addingTimeInterval(900), with: nil,
        videoURL: video ? URL(string: "https://zoom.us/j/1") : nil, place: nil)
}

final class CalcomParserTests: XCTestCase {
    func testBookingsReadTitleTimesPeopleAndVideo() throws {
        let list = try CalcomParser.bookings(Data(bookingList.utf8))
        XCTAssertEqual(list.map(\.id), ["u1", "u2"], "a cancelled booking isn't shown")
        XCTAssertEqual(list[0].title, "15 Minuten afspraak")
        XCTAssertEqual(list[0].with, "Sam")
        XCTAssertEqual(list[0].videoURL?.absoluteString, "https://app.cal.com/video/u1")
        XCTAssertEqual(list[0].place, "Cal Video")
        XCTAssertEqual(list[0].minutes, 15)
        XCTAssertEqual(list[1].title, "Intro")
        XCTAssertNil(list[1].videoURL)
        XCTAssertEqual(list[1].place, "Office, Utrecht")
        XCTAssertNil(list[1].with)
    }

    func testPlaces() {
        XCTAssertEqual(CalcomParser.place(URL(string: "https://us02web.zoom.us/j/1")!), "Zoom")
        XCTAssertEqual(CalcomParser.place(URL(string: "https://meet.google.com/abc")!), "Google Meet")
        XCTAssertNil(CalcomParser.videoLink("integrations:daily"))
        XCTAssertEqual(CalcomParser.title("Break between talks between Ahmad and Sam"), "Break between talks")
    }
}

final class CalcomScheduleTests: XCTestCase {
    func testSoonIsTenMinutesBeforeUntilFiveAfter() {
        let now = Date()
        XCTAssertNil(CalcomSchedule.soon([booking("a", in: 11, from: now)], now: now))
        XCTAssertEqual(CalcomSchedule.soon([booking("a", in: 10, from: now)], now: now)?.id, "a")
        XCTAssertEqual(CalcomSchedule.soon([booking("a", in: -4, from: now)], now: now)?.id, "a")
        XCTAssertNil(CalcomSchedule.soon([booking("a", in: -6, from: now)], now: now))
    }

    func testNextChangeIsTheWindowOrEveryMinuteInIt() {
        let now = Date()
        let later = booking("a", in: 60, from: now)
        XCTAssertEqual(CalcomSchedule.nextChange([later], now: now), later.start.addingTimeInterval(-600))
        XCTAssertEqual(CalcomSchedule.nextChange([booking("b", in: 5, from: now)], now: now), now.addingTimeInterval(60))
        XCTAssertEqual(
            CalcomSchedule.nextChange([booking("c", in: 4.5, from: now)], now: now)!.timeIntervalSince(now), 30, accuracy: 0.01,
            "ticks on the minute before the start")
        let begun = booking("d", in: -1, from: now)
        XCTAssertEqual(CalcomSchedule.nextChange([begun], now: now), begun.start.addingTimeInterval(300))
        XCTAssertNil(CalcomSchedule.nextChange([], now: now))
    }

    func testCountdownWords() {
        let now = Date()
        XCTAssertEqual(CalcomSchedule.countdown(to: now.addingTimeInterval(9.5 * 60), now: now), "10 min")
        XCTAssertEqual(CalcomSchedule.countdown(to: now.addingTimeInterval(-30), now: now), "now")
        XCTAssertEqual(CalcomSchedule.relative(to: now.addingTimeInterval((9 * 60 + 46) * 60), now: now), "in 9 h 46 min")
    }

    func testUpcomingDropsWhatEnded() {
        let now = Date()
        let list = [booking("late", in: 30, from: now), booking("over", in: -20, from: now), booking("on", in: -5, from: now)]
        XCTAssertEqual(CalcomSchedule.upcoming(list, now: now).map(\.id), ["on", "late"])
    }
}

final class CalcomClientTests: XCTestCase {
    func testAsksWithTheVersionHeaderAndOnlyGets() async throws {
        let transport = KeyedFakeTransport([
            "/v2/bookings?status=upcoming&take=10&sortStart=asc": (200, bookingList),
            "/v2/me": (200, #"{"status":"success","data":{"name":"Ahmad Alasmi","username":"amd"}}"#),
        ])
        let client = CalcomClient(key: "cal_x", transport: transport)
        let name = try await client.name()
        let upcoming = try await client.upcoming()
        XCTAssertEqual(name, "Ahmad Alasmi")
        XCTAssertEqual(upcoming.count, 2)
        XCTAssertTrue(transport.requests.allSatisfy { $0.method == "GET" && $0.headers["cal-api-version"] == "2024-08-13" })
    }

    func testARefusedKeyIsRejected() async {
        let transport = KeyedFakeTransport(["/v2/me": (401, #"{"status":"error"}"#)])
        do {
            _ = try await CalcomClient(key: "cal_old", transport: transport).name()
            XCTFail("a 401 must throw")
        } catch {
            XCTAssertEqual(error as? KeyedServiceError, .rejected)
        }
    }
}
