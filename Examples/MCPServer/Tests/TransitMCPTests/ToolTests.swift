import Foundation
import LocomoSwift
import MCP
import Testing
@testable import TransitMCP

/// A station with two platforms, and a metro every hour of the day.
@Suite struct ToolTests {
    /// Calls the tools like an AI does, through a real client.
    private func withClient(_ test: (Client) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let hours = 0..<24
        let files = [
            "agency.txt": "agency_id,agency_name,agency_url,agency_timezone\nA,Metro,https://example.com,Europe/Paris\n",
            "routes.txt": "route_id,agency_id,route_short_name,route_type\nR,A,B,1\n",
            "calendar.txt": """
            service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
            DAILY,1,1,1,1,1,1,1,20200101,20991231

            """,
            // The latitude of the last stop cannot be read.
            "stops.txt": """
            stop_id,stop_name,stop_lat,stop_lon,location_type,parent_station
            S,Orléans,47.9,1.9,1,
            S1,Orléans,47.9,1.9,0,S
            S2,Orléans,47.9,1.9,0,S
            T,Tours,north,0.7,1,

            """,
            "trips.txt": "route_id,service_id,trip_id,trip_headsign\n"
                + hours.map { "R,DAILY,T\($0),Tours\n" }.joined(),
            "stop_times.txt": "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n"
                + hours.map { "T\($0),\($0):30:00,\($0):30:00,S\($0 % 2 + 1),1\nT\($0),\($0):50:00,\($0):50:00,T,2\n" }.joined(),
        ]
        for (name, content) in files {
            try Data(content.utf8).write(to: folder.appendingPathComponent(name))
        }

        let source = DataSource(identifier: "test", displayName: "Test", staticFeedURL: folder)
        let server = await makeServer(network: source.displayName, schedule: Schedule(source: source))
        let (clientTransport, serverTransport) = InMemoryTransport.makePair()
        try await server.start(transport: serverTransport)
        let client = Client(name: "test", version: "1.0.0")
        try await client.connect(transport: clientTransport)
        try await test(client)
        await client.disconnect()
        await server.stop()
    }

    private func decode<T: Decodable>(_ type: T.Type, from result: CallTool.Result) throws -> T {
        #expect(!result.isError)
        return try JSONDecoder().decode(type, from: Data(try #require(result.content.first?.textValue).utf8))
    }

    @Test func findsStopsWithoutAccentsOrPlatforms() async throws {
        try await withClient { client in
            let result = try await client.callTool(name: "search_stops", arguments: ["name": "orleans"])
            #expect(try decode(StopList.self, from: result).stops.map(\.id) == ["S"])
        }
    }

    @Test func listsTheNextDeparturesOfEveryPlatform() async throws {
        try await withClient { client in
            let result = try await client.callTool(name: "next_departures", arguments: ["stop_id": "S", "limit": 30])
            let board = try decode(DepartureBoard.self, from: result)
            #expect(board.stop == "Orléans")
            #expect(!board.isLive)
            #expect(board.departures.allSatisfy { $0.delayInMinutes == nil })
            // The metros of tomorrow are there too, even late in the evening.
            #expect(board.departures.count >= 24)
            #expect(board.departures.allSatisfy { $0.line == "B" && $0.mode == "Subway" && $0.destination == "Tours" && !$0.isCanceled })
            // Local times: a metro leaves at half past, and Paris is never at UTC.
            #expect(board.departures.allSatisfy { $0.expected.contains(/T\d\d:30:00\+0[12]:00$/) })
            let times = try board.departures.map { try Date($0.expected, strategy: .iso8601) }
            #expect(times == times.sorted())
            #expect(try #require(times.first) > Date(timeIntervalSinceNow: -60))

            let unknown = try await client.callTool(name: "next_departures", arguments: ["stop_id": "X"])
            #expect(unknown.isError)
        }
    }

    @Test func tellsWhatCannotBeReadInTheFeed() async throws {
        try await withClient { client in
            let issues = try decode(IssueList.self, from: try await client.callTool(name: "feed_issues")).issues
            let issue = try #require(issues.first { $0.column == "stop_lat" })
            #expect(issue.kind == "invalidValue")
            #expect(issue.file == "stops.txt")
            #expect(issue.line == 5)
            #expect(issue.value == "north")
        }
    }
}
