import Foundation
import OSLog

/// Train advice from the NS Reisinformatie API (`/api/v3/trips`), from station to station: an
/// ordinary key may not ask for door-to-door advice (NS answers 400,
/// `API_KEY_NOT_ALLOWED_TO_PLAN_DOOR_TO_DOOR`). The walk to and from the station is added here.
/// Needs a key from apiportal.ns.nl, kept in the Keychain.
struct NSTravelProvider: TravelProvider {
    static let log = Logger(subsystem: "com.ahmadalasmi.wisp", category: "ns")
    /// Further than this from a station, the train alone says too little about the trip.
    static let maxWalk = 30

    let key: String
    let transport: any HTTPTransport
    private let stations: NSStationList

    init(key: String, transport: any HTTPTransport = URLSessionTransport()) {
        self.key = key
        self.transport = transport
        stations = NSStationList(key: key, transport: transport)
    }

    /// `noRoute` when either end is too far from a station, or NS has no train between them.
    func options(from: TravelPlace, to: TravelPlace, departAt: Date?, arriveBy: Date?) async throws -> [TravelOption] {
        guard let start = try await stations.nearest(to: from, maxWalk: Self.maxWalk),
            let end = try await stations.nearest(to: to, maxWalk: Self.maxWalk), start.station != end.station,
            let url = Self.url(
                from: start.station.code, to: end.station.code,
                departAt: departAt?.addingTimeInterval(Double(start.walk) * 60),
                arriveBy: arriveBy?.addingTimeInterval(-Double(end.walk) * 60))
        else { throw TravelError.noRoute }
        let options = try NSTripsParser.parse(try await transport.ns(url, key: key), walkTo: start.walk, walkFrom: end.walk)
        guard !options.isEmpty else { throw TravelError.noRoute }
        return options
    }

    /// Asks for one fixed route, only to see whether NS accepts this key. The gateway answers
    /// 401 or 403 to a wrong key; a client error other than that means the key passed. A server
    /// error says nothing about the key, so it isn't stored on that.
    func checkKey() async -> CredentialCheck {
        let (utrecht, amsterdam) = ("8400621", "8400058")
        guard let url = Self.url(from: utrecht, to: amsterdam, departAt: nil, arriveBy: nil) else { return .unreachable }
        let request = HTTPRequest(url: url, headers: ["Ocp-Apim-Subscription-Key": key, "Accept": "application/json"])
        guard let response = try? await transport.send(request) else { return .unreachable }
        if response.status != 200 {
            let answer = String(decoding: response.body.prefix(300), as: UTF8.self)
            Self.log.notice("NS key check: status \(response.status, privacy: .public), \(answer, privacy: .public)")
        }
        switch response.status {
        case 401, 403: return .rejected
        case 500...599: return .unreachable
        default: return .accepted
        }
    }

    /// `from` and `to` are station codes (UIC).
    static func url(from: String, to: String, departAt: Date?, arriveBy: Date?) -> URL? {
        guard var parts = URLComponents(string: "https://gateway.apiportal.ns.nl/reisinformatie-api/api/v3/trips") else { return nil }
        let time = arriveBy ?? departAt ?? .now
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        parts.queryItems = [
            URLQueryItem(name: "originUicCode", value: from),
            URLQueryItem(name: "destinationUicCode", value: to),
            URLQueryItem(name: "dateTime", value: formatter.string(from: time)),
            URLQueryItem(name: "searchForArrival", value: arriveBy == nil ? "false" : "true"),
        ]
        // A "+" in a query means a space; the time zone offset needs a real one.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }
}

enum NSTripsParser {
    private struct Answer: Decodable {
        struct Trip: Decodable {
            let status: String?
            let legs: [Leg]
        }
        struct Leg: Decodable {
            let cancelled: Bool?
            let travelType: String?
            let product: Product?
            let origin: Stop
            let destination: Stop
        }
        struct Product: Decodable {
            let number: String?
            let shortCategoryName: String?
            let operatorName: String?
            let type: String?
        }
        struct Stop: Decodable {
            let name: String?
            let plannedDateTime: String?
            let actualDateTime: String?
            let plannedTrack: String?
            let actualTrack: String?
        }
        let trips: [Trip]
    }

    private static let dates: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return formatter
    }()

    private static func date(_ text: String?) -> Date? { text.flatMap { dates.date(from: $0) } }

    /// `walkTo` and `walkFrom`: minutes on foot to the first station and from the last one. NS
    /// doesn't know about them, but they are part of leaving on time.
    static func parse(_ data: Data, walkTo: Int = 0, walkFrom: Int = 0) throws -> [TravelOption] {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw TravelError.unavailable }
        return answer.trips.compactMap { option($0, walkTo: walkTo, walkFrom: walkFrom) }
    }

    private static func option(_ trip: Answer.Trip, walkTo: Int, walkFrom: Int) -> TravelOption? {
        guard let first = trip.legs.first, let last = trip.legs.last,
            var departure = date(first.origin.actualDateTime) ?? date(first.origin.plannedDateTime),
            var arrival = date(last.destination.actualDateTime) ?? date(last.destination.plannedDateTime)
        else { return nil }

        var legs = trip.legs.map(leg)
        if walkTo > 0 {
            departure = departure.addingTimeInterval(-Double(walkTo) * 60)
            legs.insert(TravelLeg(kind: .walk, departure: departure, minutes: walkTo), at: 0)
        }
        if walkFrom > 0 {
            legs.append(TravelLeg(kind: .walk, departure: arrival, minutes: walkFrom))
            arrival = arrival.addingTimeInterval(Double(walkFrom) * 60)
        }

        let delays = legs.map(\.delayMinutes)
        let cancelled = trip.status == "CANCELLED" || trip.status == "NOT_POSSIBLE" || legs.contains(where: \.isCancelled)
        return TravelOption(
            departure: departure, arrival: arrival, legs: legs,
            delayMinutes: delays.max() ?? 0, isCancelled: cancelled)
    }

    private static func leg(_ leg: Answer.Leg) -> TravelLeg {
        let planned = date(leg.origin.plannedDateTime)
        let actual = date(leg.origin.actualDateTime)
        let arrival = date(leg.destination.actualDateTime) ?? date(leg.destination.plannedDateTime)
        let start = actual ?? planned
        let minutes = start.flatMap { from in arrival.map { Int(($0.timeIntervalSince(from) / 60).rounded()) } } ?? 0
        let delay = planned.flatMap { p in actual.map { Int(($0.timeIntervalSince(p) / 60).rounded()) } } ?? 0
        let type = (leg.product?.type ?? "").uppercased()
        let category = (leg.product?.shortCategoryName ?? "").uppercased()

        let kind: TravelLeg.Kind
        if leg.travelType == "WALK" || leg.travelType == "TRANSFER" || type == "WALK" {
            kind = .walk
        } else if type == "BUS" || category == "BUS" {
            kind = .bus
        } else if type == "TRAM" || category == "TRAM" {
            kind = .tram
        } else if type == "METRO" || category == "METRO" {
            kind = .metro
        } else if type == "FERRY" || category == "VEER" {
            kind = .ferry
        } else {
            kind = .rail
        }

        let line: String? =
            switch kind {
            case .walk: nil
            // A train's number means nothing to you; its operator and track do.
            case .rail: leg.product?.operatorName == "NS" || leg.product?.operatorName == nil ? "NS" : leg.product?.operatorName
            default: leg.product?.number
            }
        return TravelLeg(
            kind: kind, line: line, platform: leg.origin.actualTrack ?? leg.origin.plannedTrack,
            departure: start, minutes: minutes, delayMinutes: max(0, delay),
            isCancelled: leg.cancelled ?? false, fromStop: leg.origin.name)
    }

    /// As the crow flies times 1.3, at 5 km/h.
    static func walkMinutes(from origin: TravelPlace, toLatitude latitude: Double, longitude: Double) -> Int? {
        guard let fromLat = origin.latitude, let fromLon = origin.longitude else { return nil }
        let metresPerDegree = 111_320.0
        let dy = (latitude - fromLat) * metresPerDegree
        let dx = (longitude - fromLon) * metresPerDegree * cos(fromLat * .pi / 180)
        let metres = (dx * dx + dy * dy).squareRoot() * 1.3
        return Int((metres / 5000 * 60).rounded(.up))
    }
}
