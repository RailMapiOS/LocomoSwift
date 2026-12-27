//
//  FeedIndexTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
@testable import LocomoSwiftGTFS

@Suite("Feed Index")
struct FeedIndexTests {

    @Test("Lookups return the matching row, or nothing for an unknown ID")
    func lookups() async throws {
        let index = FeedIndex(try await Feed(contentsOfURL: Fixtures.miniGTFSFolderURL))
        #expect(index.route("R1")?.name == "North Express")
        #expect(index.stop("S2")?.name == "Bravo")
        #expect(index.trip("T2")?.headSign == "Delta via Bravo")
        #expect(index.stopTimes(forTrip: "T1").map(\.stopID) == ["S1", "S2", "S3"])
        #expect(index.stopTimes(atStop: "S1").map(\.tripID) == ["T1", "T2"])

        #expect(index.route("?") == nil)
        #expect(index.stop("?") == nil)
        #expect(index.trip("?") == nil)
        #expect(index.stopTimes(forTrip: "?").isEmpty)
        #expect(index.stopTimes(atStop: "?").isEmpty)
        #expect(index.points(forShape: "S").isEmpty)
    }

    @Test("Rows that are interleaved or out of order are joined and sorted")
    func interleavedRows() throws {
        let stopTimes = try StopTimes(from: """
        trip_id,stop_id,stop_sequence
        T1,C,3
        T2,A,1
        T1,A,1
        T2,B,2
        T1,B,2
        """, timeZone: .gmt)
        let shapes = try Shapes(from: "shape_id,shape_pt_sequence\nX,2\nY,1\nX,1\n")
        let index = FeedIndex(try Feed(stopTimes: stopTimes, shapes: shapes))

        #expect(index.stopTimes(forTrip: "T1").map(\.stopID) == ["A", "B", "C"])
        #expect(index.stopTimes(atStop: "B").map(\.tripID) == ["T2", "T1"])
        #expect(index.points(forShape: "X").map(\.sequence) == [1, 2])
    }

    @Test("An empty feed gives an empty index")
    func emptyFeed() throws {
        #expect(FeedIndex(try Feed()).stopTimes(forTrip: "T1").isEmpty)
    }

    @Test("The index agrees with filtering on the bundled SNCF export")
    func agreesWithFiltering() async throws {
        let feed = try await Feed(contentsOfURL: try #require(Fixtures.sncfZipURL))
        let index = FeedIndex(feed)
        let stopTimes = try #require(feed.stopTimes?.stopTimes)
        for trip in try #require(feed.trips).trips.prefix(50) {
            let expected = stopTimes.filter { $0.tripID == trip.tripID }.sorted { $0.stopSequenceNumber < $1.stopSequenceNumber }
            #expect(index.stopTimes(forTrip: trip.tripID).map(\.id) == expected.map(\.id))
        }
        for stop in try #require(feed.stops).stops.prefix(50) {
            #expect(index.stopTimes(atStop: stop.stopID).map(\.id) == stopTimes.filter { $0.stopID == stop.stopID }.map(\.id))
        }
    }
}
