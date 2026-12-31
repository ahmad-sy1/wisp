import XCTest

private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!

private func at(_ hour: Int, _ minute: Int = 0, day: Int = 5) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = amsterdam
    return calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
}

/// Hand-written after the documented shape of the v3 API: there is no key to fetch a real one with.
private let nsTrip = """
    {"trips":[{"status":"NORMAL","legs":[
     {"travelType":"WALK","cancelled":false,"product":{"type":"WALK"},
      "origin":{"name":"Thuis","plannedDateTime":"2026-11-05T15:36:00+0100"},
      "destination":{"name":"Nijmegen","plannedDateTime":"2026-11-05T15:42:00+0100"}},
     {"travelType":"PUBLIC_TRANSIT","cancelled":false,
      "product":{"number":"3045","shortCategoryName":"SPR","operatorName":"NS","type":"TRAIN"},
      "origin":{"name":"Nijmegen","plannedDateTime":"2026-11-05T15:42:00+0100","actualDateTime":"2026-11-05T15:46:00+0100","plannedTrack":"3","actualTrack":"4"},
      "destination":{"name":"Arnhem","plannedDateTime":"2026-11-05T15:58:00+0100"}},
     {"travelType":"PUBLIC_TRANSIT","cancelled":false,
      "product":{"number":"300","shortCategoryName":"Bus","operatorName":"Breng","type":"BUS"},
      "origin":{"name":"Arnhem, Centraal","plannedDateTime":"2026-11-05T16:04:00+0100","plannedTrack":"B"},
      "destination":{"name":"Thuis","plannedDateTime":"2026-11-05T16:21:00+0100"}}
    ]}]}
    """

/// Taken over from a real answer (December 2026), cut down to what wisp reads.
private let nsTrain = """
    {"trips":[{"status":"NORMAL","legs":[{"travelType":"PUBLIC_TRANSIT","cancelled":false,
      "product":{"number":"3618","shortCategoryName":"IC","operatorName":"NS","type":"TRAIN","displayName":"NS Intercity"},
      "origin":{"name":"Nijmegen","plannedDateTime":"2026-11-05T08:54:00+0100","actualDateTime":"2026-11-05T08:54:00+0100","plannedTrack":"1a","actualTrack":"1a"},
      "destination":{"name":"Arnhem Centraal","plannedDateTime":"2026-11-05T09:07:00+0100"}}]}]}
    """

private let nsStations = """
    {"payload":[
     {"UICCode":"8400470","lat":51.8436,"lng":5.8522,"heeftVertrektijden":true,"namen":{"lang":"Nijmegen"}},
     {"UICCode":"8400468","lat":51.8269,"lng":5.8675,"heeftVertrektijden":true,"namen":{"lang":"Nijmegen Heyendaal"}},
     {"UICCode":"1","lat":51.8360,"lng":5.8650,"heeftVertrektijden":false,"namen":{"lang":"Closed"}},
     {"UICCode":"8400071","lat":51.9850,"lng":5.8990,"heeftVertrektijden":true,"namen":{"lang":"Arnhem Centraal"}}]}
    """

private let park = TravelPlace(name: "park", latitude: 51.8360, longitude: 5.8650)
private let arnhem = TravelPlace(name: "office", latitude: 51.9870, longitude: 5.9000)

private actor RequestLog {
    var urls: [String] = []
    func add(_ url: String) { urls.append(url) }
}

private struct NSStub: HTTPTransport {
    let log: RequestLog
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        await log.add(request.url.absoluteString)
        let body = request.url.path.hasSuffix("/stations") ? nsStations : nsTrain
        return HTTPResponse(status: 200, headers: [:], body: Data(body.utf8))
    }
}

final class NSTripsTests: XCTestCase {
    func testParsesLegsWithLinesAndPlatforms() throws {
        let option = try XCTUnwrap(NSTripsParser.parse(Data(nsTrip.utf8)).first)
        XCTAssertEqual(option.departure, at(15, 36))
        XCTAssertEqual(option.arrival, at(16, 21))
        XCTAssertEqual(option.legs.map(\.kind), [.walk, .rail, .bus])
        XCTAssertEqual(option.legs[0].minutes, 6)
        XCTAssertEqual(option.legs[1].line, "NS")
        XCTAssertEqual(option.legs[1].platform, "4", "the actual track wins")
        XCTAssertEqual(option.legs[1].delayMinutes, 4)
        XCTAssertEqual(option.legs[2].line, "300")
        XCTAssertEqual(option.legs[2].platform, "B")
        XCTAssertEqual(option.delayMinutes, 4)
        XCTAssertFalse(option.isCancelled)
    }

    func testCancelledTrip() throws {
        let text = nsTrip.replacingOccurrences(of: #""status":"NORMAL""#, with: #""status":"CANCELLED""#)
        XCTAssertEqual(try NSTripsParser.parse(Data(text.utf8)).first?.isCancelled, true)
    }

    func testAddsTheWalksAroundTheTrain() throws {
        let option = try XCTUnwrap(NSTripsParser.parse(Data(nsTrain.utf8), walkTo: 14, walkFrom: 5).first)
        XCTAssertEqual(option.legs.map(\.kind), [.walk, .rail, .walk])
        XCTAssertEqual(option.departure, at(8, 40))
        XCTAssertEqual(option.arrival, at(9, 12))
        XCTAssertEqual(option.legs[1].platform, "1a")
    }

    func testBadAnswerIsAnErrorNotACrash() {
        XCTAssertThrowsError(try NSTripsParser.parse(Data("nope".utf8)))
    }

    func testAsksFromStationToStation() throws {
        let url = try XCTUnwrap(NSTravelProvider.url(from: "8400470", to: "8400071", departAt: nil, arriveBy: at(10))).absoluteString
        XCTAssertTrue(url.contains("originUicCode=8400470&destinationUicCode=8400071"), url)
        XCTAssertTrue(
            url.contains("dateTime=2026-11-05T10:00:00%2B01:00") || url.contains("2026-11-05T10%3A00%3A00%2B01%3A00"), url)
        XCTAssertTrue(url.contains("searchForArrival=true"))
    }

    func testNearestStationWithinAWalk() throws {
        let stations = try NSStationParser.parse(Data(nsStations.utf8))
        XCTAssertEqual(stations.map(\.name), ["Nijmegen", "Nijmegen Heyendaal", "Arnhem Centraal"], "one without departures left out")
        let near = try XCTUnwrap(NSStationParser.nearest(in: stations, to: park, maxWalk: 30))
        XCTAssertEqual(near.station.name, "Nijmegen Heyendaal")
        XCTAssertEqual(near.walk, 17)
        XCTAssertNil(NSStationParser.nearest(in: stations, to: park, maxWalk: 10))
    }

    /// NS refuses door-to-door advice for an ordinary key, and the Settings page promises that
    /// your address only goes to Apple.
    func testNSHearsStationsAndNeverCoordinates() async throws {
        let log = RequestLog()
        let provider = NSTravelProvider(key: "k", transport: NSStub(log: log))
        let options = try await provider.options(from: park, to: arnhem, departAt: at(8, 30), arriveBy: nil)
        _ = try await provider.options(from: park, to: arnhem, departAt: at(8, 30), arriveBy: nil)
        XCTAssertEqual(options.first?.legs.map(\.kind), [.walk, .rail, .walk])
        let urls = await log.urls
        XCTAssertEqual(urls.filter { $0.contains("/stations") }.count, 1, "the station list is kept")
        XCTAssertFalse(urls.contains { $0.contains("51.8") || $0.lowercased().contains("lat") }, "\(urls)")
        let trip = try XCTUnwrap(urls.last)
        XCTAssertTrue(trip.contains("08:47:00") || trip.contains("08%3A47%3A00"), "17 minutes of walking first: \(trip)")
    }

    func testTooFarFromAStationFallsBack() async throws {
        let apple = MockTravelProvider { _, _ in [TravelOption(departure: at(9), arrival: at(10))] }
        let far = TravelPlace(name: "far", latitude: 51.70, longitude: 5.60)
        let ns = NSTravelProvider(key: "k", transport: NSStub(log: RequestLog()))
        let provider = TransitProvider(route: ns, live: OVapiLiveTimes(), fallback: apple)
        let options = try await provider.options(from: far, to: arnhem, departAt: at(9), arriveBy: nil)
        XCTAssertEqual(options.map(\.minutes), [60])
        XCTAssertEqual(options.first?.legs, [])
        XCTAssertEqual(options.first?.gap, .noTrain)
    }

    /// A refused key or an outage isn't "no train": the provider says so, and the store then asks
    /// for the total time, unless there are still trains to show.
    func testNoAnswerFromNSGivesATotalTime() async throws {
        let ns = MockTravelProvider { _, _ in throw TravelError.unavailable }
        let apple = MockTravelProvider { _, _ in [TravelOption(departure: at(9), arrival: at(10))] }
        let provider = TransitProvider(route: ns, live: OVapiLiveTimes(), fallback: apple)
        do {
            _ = try await provider.options(from: park, to: arnhem, departAt: at(9), arriveBy: nil)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TravelError, .unavailable)
        }
        let estimate = try await provider.estimate(.noAnswer, from: park, to: arnhem, departAt: at(9), arriveBy: nil)
        XCTAssertEqual(estimate.map(\.minutes), [60])
        XCTAssertEqual(estimate.map(\.gap), [.noAnswer])

        let train = TravelOption(departure: at(9), arrival: at(10), legs: [TravelLeg(kind: .rail, minutes: 60)])
        XCTAssertTrue(TransitProvider.needsEstimate(insteadOf: []))
        XCTAssertTrue(TransitProvider.needsEstimate(insteadOf: estimate), "an old total time is asked again")
        XCTAssertFalse(TransitProvider.needsEstimate(insteadOf: [train]), "known trains stay")
    }

    func testRejectedKeyIsMissingKey() async {
        struct Refuse: HTTPTransport {
            func send(_ request: HTTPRequest) async throws -> HTTPResponse { HTTPResponse(status: 401, headers: [:], body: Data()) }
        }
        do {
            _ = try await NSTravelProvider(key: "k", transport: Refuse()).options(from: park, to: arnhem, departAt: nil, arriveBy: nil)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TravelError, .missingKey)
        }
    }
}

final class OVapiTests: XCTestCase {
    private let stops = #"{"nmgbus":{"TimingPointTown":"Nijmegen","TimingPointName":"Nijmegen, Centraal Station","StopAreaCode":"nmgbus"}}"#
    private let passes = """
        {"nmgbus":{"60001005":{"Stop":{},"GeneralMessages":{},"Passes":{
          "a":{"LinePublicNumber":"300","TargetDepartureTime":"2026-11-05T16:04:00","ExpectedDepartureTime":"2026-11-05T16:09:00","TripStopStatus":"DRIVING"},
          "b":{"LinePublicNumber":"33","TargetDepartureTime":"2026-11-05T16:10:00","ExpectedDepartureTime":"2026-11-05T16:10:00","TripStopStatus":"CANCEL"}
        }}}}
        """

    func testIndexAndPasses() throws {
        XCTAssertEqual(try OVapiParser.stopIndex(Data(stops.utf8))["nijmegen centraal station"], "nmgbus")
        let found = try OVapiParser.passes(Data(passes.utf8))
        XCTAssertEqual(
            found,
            [
                .init(line: "300", planned: at(16, 4), delayMinutes: 5, isCancelled: false),
                .init(line: "33", planned: at(16, 10), delayMinutes: 0, isCancelled: true),
            ])
    }

    private struct Answers: HTTPTransport {
        let stops: String
        let passes: String
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            HTTPResponse(status: 200, headers: [:], body: Data((request.url.path.hasSuffix("stopareacode") ? stops : passes).utf8))
        }
    }

    private func option(line: String, departure: Date) -> TravelOption {
        TravelOption(
            departure: departure, arrival: departure.addingTimeInterval(600),
            legs: [TravelLeg(kind: .bus, line: line, departure: departure, minutes: 10, fromStop: "Nijmegen, Centraal Station")])
    }

    func testEnrichAddsTheDelay() async {
        let live = OVapiLiveTimes(transport: Answers(stops: stops, passes: passes))
        let result = await live.enrich(option(line: "300", departure: at(16, 4)), now: at(15, 50))
        XCTAssertEqual(result.delayMinutes, 5)
        XCTAssertEqual(result.legs[0].delayMinutes, 5)
    }

    func testEnrichMarksCancellation() async {
        let live = OVapiLiveTimes(transport: Answers(stops: stops, passes: passes))
        let result = await live.enrich(option(line: "33", departure: at(16, 10)), now: at(15, 50))
        XCTAssertTrue(result.isCancelled)
    }

    func testFailureLeavesTheOptionAlone() async {
        let live = OVapiLiveTimes(transport: Answers(stops: "garbage", passes: "garbage"))
        let original = option(line: "300", departure: at(16, 4))
        let result = await live.enrich(original, now: at(15, 50))
        XCTAssertEqual(result, original)
    }

    func testFarAheadAsksNothing() async {
        let live = OVapiLiveTimes(transport: Answers(stops: stops, passes: passes))
        let result = await live.enrich(option(line: "300", departure: at(20)), now: at(15))
        XCTAssertEqual(result.delayMinutes, 0)
    }
}

final class RainParserTests: XCTestCase {
    func testBuienradar() {
        let forecast = RainParser.buienradar("000|15:40\n109|15:45\n141|15:50\nbad line\n", now: at(15, 38))
        XCTAssertEqual(forecast.points.map(\.time), [at(15, 40), at(15, 45), at(15, 50)])
        XCTAssertEqual(forecast.points[0].millimetresPerHour, 0)
        XCTAssertEqual(forecast.points[1].millimetresPerHour, 1, accuracy: 0.001)
        XCTAssertEqual(forecast.points[2].millimetresPerHour, 10, accuracy: 0.001)
    }

    func testBuienradarPastMidnight() {
        let forecast = RainParser.buienradar("000|23:55\n000|00:00\n000|00:05\n", now: at(23, 50))
        XCTAssertEqual(forecast.points.map(\.time), [at(23, 55), at(0, 0, day: 6), at(0, 5, day: 6)])
    }

    func testOpenMeteo() throws {
        let body = #"{"minutely_15":{"time":[1000,1900],"precipitation":[0.5,null]}}"#
        let forecast = try RainParser.openMeteo(Data(body.utf8))
        XCTAssertEqual(forecast.points.map(\.millimetresPerHour), [2, 0])
    }

    func testFallbackUsesTheNextOne() async throws {
        struct Broken: RainProvider {
            func forecast(at place: TravelPlace, now: Date) async throws -> RainForecast { throw TravelError.unavailable }
        }
        let good = RainForecast(points: [.init(time: at(10), millimetresPerHour: 1)])
        let provider = FallbackRainProvider(providers: [Broken(), MockRainProvider(answer: good)])
        let answer = try await provider.forecast(at: TravelPlace(name: "x"), now: at(10))
        XCTAssertEqual(answer, good)
    }
}
