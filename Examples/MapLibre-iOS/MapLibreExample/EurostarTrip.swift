import CoreLocation
import LocomoSwiftGTFS
import LocomoSwiftMapKit

/// What the map needs to know about a trip. Nothing here depends on MapLibre.
struct EurostarTrip: Sendable {
    struct Station: Sendable {
        let name: String
        let coordinate: CLLocationCoordinate2D
    }

    let trainNumber: String
    let line: [CLLocationCoordinate2D]
    let stations: [Station]

    /// Downloads the Eurostar schedule, and keeps one train to the given station.
    ///
    /// Many railways do not publish shapes: trips without one are left out.
    @concurrent
    static func load(to headSign: String) async throws -> EurostarTrip {
        let feed = try await Feed(from: .eurostar)
        let index = FeedIndex(feed)

        for trip in feed.trips where trip.headSign == headSign {
            guard let shapeID = trip.shapeID else { continue }
            let line = index.coordinates(forShape: shapeID)
            guard line.count >= 2 else { continue }

            let stations = index.stopTimes(forTrip: trip.tripID).compactMap { stopTime -> Station? in
                guard let stop = index.stop(stopTime.stopID), let coordinate = stop.coordinate else { return nil }
                return Station(name: stop.name ?? stop.stopID, coordinate: coordinate)
            }
            return EurostarTrip(trainNumber: trip.shortName ?? trip.tripID, line: line, stations: stations)
        }
        throw NoShape(headSign: headSign)
    }

    struct NoShape: LocalizedError {
        let headSign: String
        var errorDescription: String? { "No train to \(headSign) has a shape in the schedule." }
    }
}
