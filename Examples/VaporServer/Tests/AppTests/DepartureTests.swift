@testable import App
import Foundation
import LocomoSwift
import Testing
import VaporTesting

/// A station with two platforms, and a train every hour of the day.
@Suite struct DepartureTests {
    private func withServer(_ test: (Application) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let hours = 0..<24
        let files = [
            "agency.txt": "agency_id,agency_name,agency_url,agency_timezone\nA,Rail,https://example.com,Europe/Paris\n",
            "routes.txt": "route_id,agency_id,route_short_name,route_type\nR,A,R,2\n",
            "calendar.txt": """
            service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
            DAILY,1,1,1,1,1,1,1,20200101,20991231

            """,
            "stops.txt": """
            stop_id,stop_name,stop_lat,stop_lon,location_type,parent_station
            S,Orléans,47.9,1.9,1,
            S1,Orléans,47.9,1.9,0,S
            S2,Orléans,47.9,1.9,0,S
            T,Tours,47.4,0.7,1,

            """,
            "trips.txt": "route_id,service_id,trip_id,trip_headsign,trip_short_name\n"
                + hours.map { "R,DAILY,T\($0),Tours,\(100 + $0)\n" }.joined(),
            "stop_times.txt": "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n"
                + hours.map { "T\($0),\($0):30:00,\($0):30:00,S\($0 % 2 + 1),1\nT\($0),\($0):50:00,\($0):50:00,T,2\n" }.joined(),
        ]
        for (name, content) in files {
            try Data(content.utf8).write(to: folder.appendingPathComponent(name))
        }

        let source = DataSource(identifier: "test", displayName: "Test", staticFeedURL: folder)
        try await withApp(configure: { routes($0, schedule: Schedule(source: source)) }, test)
    }

    @Test func findsStationsWithoutAccentsOrPlatforms() async throws {
        try await withServer { app in
            try await app.testing().test(.GET, "stops?name=orleans") { response async throws in
                #expect(response.status == .ok)
                #expect(try response.content.decode([StopResponse].self).map(\.id) == ["S"])
            }
        }
    }

    @Test func listsTheNextDeparturesOfEveryPlatform() async throws {
        try await withServer { app in
            try await app.testing().test(.GET, "stops/S/departures?limit=30") { response async throws in
                #expect(response.status == .ok)
                let board = try response.content.decode(DeparturesResponse.self)
                #expect(board.stop == "Orléans")
                #expect(!board.isLive)
                // The trains of tomorrow are there too, even late in the evening.
                #expect(board.departures.count >= 24)
                let times = board.departures.map(\.expected)
                #expect(times == times.sorted())
                #expect(try #require(times.first) > Date(timeIntervalSinceNow: -60))
                #expect(board.departures.allSatisfy { $0.destination == "Tours" && !$0.isCanceled })
            }
        }
    }

    @Test func rejectsAnUnknownStop() async throws {
        try await withServer { app in
            try await app.testing().test(.GET, "stops/X/departures") { response async in
                #expect(response.status == .notFound)
            }
        }
    }
}
