//
//  FeedLoadingTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import LocomoSwift
import LocomoSwiftGTFS

@Suite("Feed Loading")
struct FeedLoadingTests {

    @Test("Loading the MiniGTFS folder fixture yields the expected counts across every collection")
    func loadsFromLocalFolder() async throws {
        let feed = try await Feed(contentsOfURL: Fixtures.miniGTFSFolderURL)

        #expect(feed.agencies.count == 1)
        #expect(feed.routes.count == 1)
        #expect(feed.stops.count == 4)
        #expect(feed.trips.count == 2)
        #expect(feed.stopTimes.count == 6)
        #expect(feed.calendarDates.count == 2)
    }

    @Test("Loading the MiniGTFS.zip via a file:// URL yields a feed equivalent to the folder version")
    func loadsFromLocalZip() async throws {
        let folder = try await Feed(contentsOfURL: Fixtures.miniGTFSFolderURL)
        let zipped = try await Feed(contentsOfURL: Fixtures.miniGTFSZipURL)

        #expect(folder.agencies.count == zipped.agencies.count)
        #expect(folder.stops.count == zipped.stops.count)
        #expect(folder.trips.count == zipped.trips.count)
        #expect(folder.stopTimes.count == zipped.stopTimes.count)

        let folderStopIDs = (folder.stops.stops.map(\.stopID)).sorted()
        let zippedStopIDs = (zipped.stops.stops.map(\.stopID)).sorted()
        #expect(folderStopIDs == zippedStopIDs)

        let folderTripIDs = (folder.trips.trips.map(\.tripID)).sorted()
        let zippedTripIDs = (zipped.trips.trips.map(\.tripID)).sorted()
        #expect(folderTripIDs == zippedTripIDs)
    }

    @Test("In strict mode, loading a folder missing agency.txt fails")
    func missingAgencyThrows() async throws {
        let dir = try Fixtures.makeTempCopyOfMiniGTFS()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.removeItem(at: dir.appendingPathComponent("agency.txt"))

        await #expect(throws: (any Error).self) {
            _ = try await Feed(contentsOfURL: dir, mode: .strict)
        }
    }

    @Test("Every stop time has an arrival and a departure")
    func stopTimesHaveTimes() async throws {
        let feed = try await Feed(contentsOfURL: Fixtures.miniGTFSFolderURL)
        let stopTimes = feed.stopTimes
        #expect(stopTimes.stopTimes.allSatisfy { $0.arrival != nil })
        #expect(stopTimes.stopTimes.allSatisfy { $0.departure != nil })
    }
}
