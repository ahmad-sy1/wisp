import Foundation

struct NSStation: Equatable, Sendable {
    /// What the trips API takes for a station, "8400470".
    let code: String
    let name: String
    let latitude: Double
    let longitude: Double

    var place: TravelPlace { TravelPlace(name: name, latitude: latitude, longitude: longitude) }
}

/// Every station NS knows, fetched once per launch. Which one is nearest is worked out here, so
/// NS only hears a station and never where you live.
actor NSStationList {
    private let key: String
    private let transport: any HTTPTransport
    private var stations: [NSStation] = []

    init(key: String, transport: any HTTPTransport) {
        self.key = key
        self.transport = transport
    }

    /// The nearest station, nil when the walk there takes longer than `maxWalk` minutes.
    func nearest(to place: TravelPlace, maxWalk: Int) async throws -> (station: NSStation, walk: Int)? {
        if stations.isEmpty {
            let url = URL(string: "https://gateway.apiportal.ns.nl/reisinformatie-api/api/v2/stations")!
            stations = try NSStationParser.parse(try await transport.ns(url, key: key))
        }
        return NSStationParser.nearest(in: stations, to: place, maxWalk: maxWalk)
    }
}

enum NSStationParser {
    static func parse(_ data: Data) throws -> [NSStation] {
        struct Answer: Decodable {
            struct Station: Decodable {
                struct Names: Decodable { let lang: String? }
                let UICCode: String?
                let lat: Double?
                let lng: Double?
                let heeftVertrektijden: Bool?
                let namen: Names?
            }
            let payload: [Station]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw TravelError.unavailable }
        return answer.payload.compactMap { station in
            guard let code = station.UICCode, let lat = station.lat, let lng = station.lng, station.heeftVertrektijden != false
            else { return nil }
            return NSStation(code: code, name: station.namen?.lang ?? "", latitude: lat, longitude: lng)
        }
    }

    static func nearest(in stations: [NSStation], to place: TravelPlace, maxWalk: Int) -> (station: NSStation, walk: Int)? {
        let walks = stations.compactMap { station in
            NSTripsParser.walkMinutes(from: place, toLatitude: station.latitude, longitude: station.longitude)
                .map { (station: station, walk: $0) }
        }
        guard let best = walks.min(by: { $0.walk < $1.walk }), best.walk <= maxWalk else { return nil }
        return best
    }
}

extension HTTPTransport {
    /// One question to the NS gateway: the body of a 200, an error otherwise.
    func ns(_ url: URL, key: String) async throws -> Data {
        let response = try await send(HTTPRequest(url: url, headers: ["Ocp-Apim-Subscription-Key": key, "Accept": "application/json"]))
        switch response.status {
        case 200: return response.body
        case 401, 403: throw TravelError.missingKey
        default:
            NSTravelProvider.log.notice("NS: status \(response.status, privacy: .public) for \(url.path, privacy: .public)")
            throw TravelError.unavailable
        }
    }
}
