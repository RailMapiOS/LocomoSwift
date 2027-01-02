import Foundation
import LocomoSwift
import MCP

struct StopList: Codable {
    struct Stop: Codable {
        let id: String
        let name: String
        let latitude: Double?
        let longitude: Double?
    }

    let stops: [Stop]
}

struct DepartureBoard: Codable {
    struct Departure: Codable {
        /// The name of the line, such as `B`.
        let line: String?
        /// The kind of vehicle, such as `Subway` or `Bus`.
        let mode: String?
        /// What the provider calls the trip: a destination, or a number for SNCF.
        let headSign: String?
        let destination: String?
        let scheduled: String?
        /// The scheduled time with the delay, if there is one.
        let expected: String
        /// `nil` if the provider says nothing about this trip: it may not be on time.
        let delayInMinutes: Int?
        let isCanceled: Bool
    }

    let stop: String
    /// A model does not know what time it is.
    let now: String
    /// `false` when the provider does not send its realtime updates.
    let isLive: Bool
    let departures: [Departure]
}

struct IssueList: Codable {
    struct Issue: Codable {
        let kind: String
        let file: String
        let column: String?
        /// The line and the value of the first occurrence.
        let line: Int?
        let value: String?
        let reason: String?
        let count: Int
    }

    let issues: [Issue]
}

/// The model reads the descriptions to choose a tool, and to fill in its arguments.
func makeServer(network: String, schedule: Schedule) async -> Server {
    let server = Server(
        name: "transit",
        version: "1.0.0",
        instructions: "Stops and next departures of this public transport network: \(network)."
    )

    struct Search: Decodable { let name: String }
    await server.addTool(
        Tool(
            name: "search_stops",
            description: "Finds the stops whose name contains a text, ignoring case and accents. Gives the identifiers that next_departures needs.",
            inputSchema: [
                "type": "object",
                "properties": ["name": ["type": "string", "description": "The name of the stop, or a part of it"]],
                "required": ["name"],
            ],
            annotations: [.readOnly]
        ),
        arguments: Search.self
    ) { search, _ in
        let stops = try await schedule.current().stations
            .filter { $0.name?.range(of: search.name, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            // The closest names first: "Empalot" before "Empalot Sud".
            .sorted { ($0.name ?? "").count < ($1.name ?? "").count }
            .prefix(20)
        return try json(StopList(stops: stops.map {
            .init(id: $0.stopID, name: $0.name ?? $0.stopID, latitude: $0.latitude, longitude: $0.longitude)
        }))
    }

    struct Next: Decodable {
        let stopID: String
        let limit: Int?

        enum CodingKeys: String, CodingKey {
            case stopID = "stop_id", limit
        }
    }
    await server.addTool(
        Tool(
            name: "next_departures",
            description: """
            The next departures from a stop, for all its lines together, with delays and cancellations. \
            Times are local. A departure without delayInMinutes has no realtime information: its time is only the one of the schedule, even if isLive is true. \
            isLive tells whether the network sent its realtime updates, which may leave out some lines.
            """,
            inputSchema: [
                "type": "object",
                "properties": [
                    "stop_id": ["type": "string", "description": "An identifier given by search_stops"],
                    "limit": [
                        "type": "integer", "minimum": 1, "maximum": 100, "default": 10,
                        "description": "How many departures to return. Ask for more if the line you look for is missing.",
                    ],
                ],
                "required": ["stop_id"],
            ],
            annotations: [.readOnly]
        ),
        arguments: Next.self
    ) { arguments, _ in
        let live = try await schedule.currentLive()
        guard let board = departures(from: arguments.stopID, limit: min(max(arguments.limit ?? 10, 1), 100), in: live) else {
            return .error("No stop has the identifier \(arguments.stopID). Use search_stops to find it.")
        }
        return try json(board)
    }

    await server.addTool(
        Tool(
            name: "feed_issues",
            description: "The problems found in the schedule data of the network, such as missing files or unreadable values. Similar problems are counted together.",
            annotations: [.readOnly]
        )
    ) { _, _ in
        try json(IssueList(issues: await schedule.current().issues.map {
            .init(kind: $0.kind.rawValue, file: $0.file, column: $0.column, line: $0.line, value: $0.value, reason: $0.reason, count: $0.count)
        }))
    }

    return server
}

/// Returns `nil` if the stop does not exist.
private func departures(from id: LSID, limit: Int, in live: Schedule.Live) -> DepartureBoard? {
    guard let stop = live.snapshot.index.stop(id) else { return nil }
    let now = Date()
    let today = ServiceDate(now, in: live.snapshot.timeZone)
    // With the offset of the network, so that the model has nothing to convert.
    let format = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: live.snapshot.timeZone)

    // After midnight, the last trips still belong to the day before. Late in
    // the evening, the next ones belong to the day after.
    let next = [-1, 0, 1]
        .flatMap { day in
            live.snapshot.stopIDs(of: id).flatMap { live.index.departures(atStop: $0, on: today.advanced(by: day)) }
        }
        .compactMap { departure in departure.departure.map { (departure, $0) } }
        .filter { $0.1 >= now }
        .sorted { $0.1 < $1.1 }
        .prefix(limit)

    return DepartureBoard(stop: stop.name ?? id, now: now.formatted(format), isLive: live.hasUpdates, departures: next.map { departure, time in
        let route = (departure.trip?.routeID ?? departure.update?.trip.routeID).flatMap(live.snapshot.index.route)
        let lastStop = live.index.stopTimes(forTrip: departure.tripID, on: departure.day, startingAt: departure.id.startTime).last
        return DepartureBoard.Departure(
            line: route?.shortName ?? route?.name,
            mode: route?.type.description,
            headSign: departure.trip?.headSign,
            destination: lastStop.flatMap { live.snapshot.index.stop($0.stopID)?.name },
            scheduled: departure.scheduledDeparture?.formatted(format),
            expected: time.formatted(format),
            delayInMinutes: departure.departureDelay.map { Int($0 / 60) },
            isCanceled: departure.status == .canceled || departure.status == .skipped
        )
    })
}

private func json(_ value: some Encodable) throws -> CallTool.Result {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return .text(String(decoding: try encoder.encode(value), as: UTF8.self))
}
