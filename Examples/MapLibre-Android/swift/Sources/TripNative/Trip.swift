import Foundation
import LocomoSwiftGTFS

/// A trip, ready to be sent to Kotlin.
struct Trip: Encodable {
    struct Station: Encodable {
        let name: String
        let latitude: Double
        let longitude: Double
    }

    let trainNumber: String
    /// Pairs of `[longitude, latitude]`.
    let line: [[Double]]
    let stations: [Station]

    static func load(from file: URL, to headSign: String) async throws -> Trip {
        let feed = try await Feed(contentsOfURL: file)
        let index = FeedIndex(feed)

        for trip in feed.trips where trip.headSign == headSign {
            guard let shapeID = trip.shapeID else { continue }
            let points = index.points(forShape: shapeID)
            guard points.count >= 2 else { continue }

            let stations = index.stopTimes(forTrip: trip.tripID).compactMap { stopTime -> Station? in
                guard let stop = index.stop(stopTime.stopID),
                      let latitude = stop.latitude, let longitude = stop.longitude else { return nil }
                return Station(name: stop.name ?? stop.stopID, latitude: latitude, longitude: longitude)
            }
            return Trip(
                trainNumber: trip.shortName ?? trip.tripID,
                line: points.map { [$0.longitude, $0.latitude] },
                stations: stations
            )
        }
        throw NoShape(headSign: headSign)
    }

    struct NoShape: LocalizedError {
        let headSign: String
        var errorDescription: String? { "No train to \(headSign) has a shape in the schedule." }
    }
}
