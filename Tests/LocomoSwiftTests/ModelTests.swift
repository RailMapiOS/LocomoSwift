//
//  ModelTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import LocomoSwiftGTFS

@Suite("Models")
struct ModelTests {

    // MARK: Identity

    @Test("Rows are identified by their GTFS identifier")
    func identifiers() throws {
        #expect(Stop(stopID: "S1").id == "S1")
        #expect(Route(routeID: "R1").id == "R1")
        #expect(Trip(tripID: "T1").id == "T1")
        #expect(Agency(agencyID: "A1", name: "Acme").id == "A1")
        #expect(Agency(name: "Acme").id == "Acme")
    }

    @Test("The same row read twice is equal, and found in a set")
    func equality() throws {
        func check<Row: Hashable>(_ csv: String, _ read: (String) throws -> [Row]) throws {
            let first = try read(csv), second = try read(csv)
            #expect(first == second)
            #expect(first.count == 2 && Set(first + second).count == 2, "every column counts")
            #expect(Set(first).contains(second[0]))
        }
        try check("agency_id,agency_name,agency_url,agency_timezone,agency_phone\nA,Acme,https://a.fr,Europe/Paris,1\nA,Acme,https://a.fr,Europe/Paris,2") {
            Array(try Agencies(from: $0))
        }
        try check("route_id,route_type,route_color\nR,109,FF0000\nR,100,FF0000") { try Routes(from: $0).routes }
        try check("stop_id,stop_name,stop_lat,stop_lon,platform_code\nS,Alpha,48,2,A\nS,Alpha,48,2,B") { try Stops(from: $0).stops }
        try check("trip_id,route_id,service_id,direction_id\nT,R,W,0\nT,R,W,1") { try Trips(from: $0).trips }
    }

    // MARK: Trips

    @Test("Trips decode their direction, accessibility and bikes")
    func tripFields() throws {
        let trips = try Trips(from: """
        route_id,service_id,trip_id,direction_id,wheelchair_accessible,bikes_allowed
        R,W,T1,0,1,2
        R,W,T2,1,2,1
        R,W,T3,,0,0
        R,W,T4,,,
        R,W,T5,2,x,3
        """)
        #expect(trips.map(\.direction) == [.outbound, .inbound, nil, nil, nil])
        #expect(trips.map(\.accessibility) == [.partialOrFull, .notAccessible, .unknownOrInherits, nil, nil])
        #expect(trips.map(\.bikesAllowed) == [.notAllowed, .allowed, .unknown, nil, nil])
    }

    @Test("A single trip record is read like a file")
    func tripRecord() throws {
        let trip = try Trip(from: "R,W,T1,1", using: [.routeID, .serviceID, .tripID, .direction])
        #expect(trip == Trip(routeID: "R", serviceID: "W", tripID: "T1", direction: .inbound))
    }

    // MARK: Collections

    @Test("Collections can be used like arrays, and are empty by default")
    func collections() async throws {
        let empty = Feed()
        #expect(empty.agencies.isEmpty && empty.routes.isEmpty && empty.stops.isEmpty && empty.trips.isEmpty)
        #expect(empty.stopTimes.isEmpty && empty.shapes.isEmpty)
        #expect(empty.serviceCalendars.isEmpty && empty.calendarDates.isEmpty)

        var feed = try await Feed(contentsOfURL: Fixtures.miniGTFSFolderURL)
        #expect(feed.stops.count == 4)
        #expect(feed.stops.first == feed.stops[0])
        #expect(feed.stops.last?.stopID == feed.stops.stops.last?.stopID)
        #expect(feed.stops.reversed().map(\.id) == feed.stops.stops.map(\.id).reversed())
        feed.stops[0].name = "Renamed"
        #expect(feed.stops.first?.name == "Renamed")
    }

    // MARK: Strict mode

    @Test("Strict mode says where the problem is", arguments: [
        ("stops", "stop_id,stop_name,stop_lat,stop_lon\nS1,A,48,2\nS2,B,north,2", 3, "stop_lat", "north", FeedIssue.Kind.invalidValue),
        ("stops", "stop_id,stop_name,stop_lat,stop_lon\r\nS1,\"A\nB\",48,2\r\n,B,48,2", 4, "stop_id", nil, .skippedRow),
        ("stops", "stop_id,stop_name,stop_lat,stop_lon\nS1,\"A,48,2", 2, nil, nil, .skippedRow),
        ("stops", "stop_id,stop_name,stop_lat,stop_lon\nS1,A,48,2,5", 2, nil, nil, .skippedRow),
        ("stops", "stop_name,stop_lat,stop_lon\nA,48,2", nil, "stop_id", nil, .missingColumn),
        ("routes", "route_id,route_type\nR1,9999", 2, "route_type", "9999", .invalidValue),
        ("calendar_dates", "service_id,date,exception_type\nW,20260101,1\nW,20260230,1", 3, "date", "20260230", .skippedRow),
        ("calendar", "service_id,start_date,end_date\nW,20260101,20260131", nil, "monday", nil, .missingColumn),
        ("shapes", "shape_id,shape_pt_lat,shape_pt_lon,shape_pt_sequence\nX,48,2,one", 2, "shape_pt_sequence", "one", .invalidValue),
        ("agency", "agency_name,agency_url,agency_timezone\n", nil, nil, nil, .missingFile),
    ] as [(String, String, Int?, String?, String?, FeedIssue.Kind)])
    func strictErrors(
        name: String, content: String, line: Int?, column: String?, value: String?, kind: FeedIssue.Kind
    ) async throws {
        let folder = try Fixtures.makeTempCopyOfMiniGTFS()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(content.utf8).write(to: folder.appendingPathComponent("\(name).txt"))
        let issue = await #expect(throws: FeedIssue.self) { try await Feed(contentsOfURL: folder, mode: .strict) }
        #expect(issue?.file == "\(name).txt")
        #expect(issue?.line == line)
        #expect(issue?.column == column)
        #expect(issue?.value == value)
        #expect(issue?.kind == kind)
        #expect(issue?.localizedDescription.hasPrefix("\(name).txt") == true)
    }

    @Test("A malformed row says why it could not be read")
    func reasons() {
        let quote = #expect(throws: FeedIssue.self) { try Stops(from: "stop_id,stop_name\nS1,\"A") }
        #expect(quote?.reason == LSError.quoteExpected.localizedDescription)
        #expect(quote?.localizedDescription == "stops.txt:2: skippedRow: A quote was expected, but not found")
    }
}
