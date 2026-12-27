import LocomoSwift
import Vapor

struct StopResponse: Content {
    let id: String
    let name: String
    let latitude: Double?
    let longitude: Double?
}

struct DeparturesResponse: Content {
    struct Departure: Content {
        /// What the provider calls the train: a destination, or a number for SNCF.
        let headSign: String?
        let destination: String?
        let scheduled: Date?
        /// The scheduled time with the delay, if there is one.
        let expected: Date
        let delayInMinutes: Int
        let isCanceled: Bool
    }

    let stop: String
    /// `false` when the times are only those of the schedule.
    let isLive: Bool
    let departures: [Departure]
}

func routes(_ app: Application, schedule: Schedule) {
    // GET /stops?name=rennes
    app.get("stops") { request async throws -> [StopResponse] in
        let name: String = try request.query.get(at: "name")
        return try await schedule.current().stations
            .filter { $0.name?.range(of: name, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            .prefix(20)
            .map { StopResponse(id: $0.stopID, name: $0.name ?? $0.stopID, latitude: $0.latitude, longitude: $0.longitude) }
    }

    // GET /stops/:id/departures?limit=10
    app.get("stops", ":id", "departures") { request async throws -> DeparturesResponse in
        let id = try request.parameters.require("id")
        let limit = min(max(request.query["limit"] ?? 10, 1), 100)
        let live = try await schedule.currentLive()
        guard let stop = live.snapshot.index.stop(id) else {
            throw Abort(.notFound, reason: "No stop has the identifier \(id).")
        }

        let now = Date()
        let today = ServiceDate(now, in: live.snapshot.timeZone)

        // After midnight, the last trains still belong to the day before. Late in
        // the evening, the next ones belong to the day after.
        let departures = [-1, 0, 1].flatMap { day in
            live.snapshot.stopIDs(of: id).flatMap { live.index.departures(atStop: $0, on: today.advanced(by: day)) }
        }
        let next = departures
            .compactMap { departure in departure.departure.map { (departure, $0) } }
            .filter { $0.1 >= now }
            .sorted { $0.1 < $1.1 }
            .prefix(limit)

        return DeparturesResponse(stop: stop.name ?? id, isLive: live.hasUpdates, departures: next.map { departure, time in
            let lastStop = live.index.stopTimes(forTrip: departure.tripID, on: departure.day).last
            return DeparturesResponse.Departure(
                headSign: departure.trip?.headSign,
                destination: lastStop.flatMap { live.snapshot.index.stop($0.stopID)?.name },
                scheduled: departure.scheduledDeparture,
                expected: time,
                delayInMinutes: Int((departure.departureDelay ?? 0) / 60),
                isCanceled: departure.status == .canceled || departure.status == .skipped
            )
        })
    }
}
