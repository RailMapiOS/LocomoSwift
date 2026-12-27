//
//  CSVByteReaderTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
@testable import LocomoSwiftGTFS

@Suite("CSV Byte Reader")
struct CSVByteReaderTests {

    /// Reads every record as strings, with as many fields as the first one.
    private func records(_ content: String, count: Int) throws -> [[String]] {
        var content = content
        return try content.withUTF8 { bytes in
            var reader = CSVByteReader(bytes)
            var records: [[String]] = []
            while reader.advanceToNextRecord() {
                var record: [String] = []
                let values = reader
                let found = try reader.readRecord { _, field in record.append(values.string(field)) }
                guard found == count else { throw LSError.headerRecordMismatch }
                records.append(record)
            }
            return records
        }
    }

    @Test("Both CSV readers agree", arguments: [
        "a,b\nc,d", "a,b\r\nc,d\r\n", "a,b\rc,d", "\u{FEFF}a,b\n\n\nc,d\n", ",\na,\n,b\n",
        "\"a\",\"b\"\n\"c,c\",d", "\"a \"\"x\"\"\",b\n\"\"\"\",\"\"", "\"a\nb\",\"c\r\nd\"\n", "a\"b,5\"\nÉvry,\"日本, 東京\"",
        " a , b \n", "",
    ])
    func matchesStringParsing(content: String) throws {
        let expected = try content.splitRecords().map { try String($0).readRecord() }
        #expect(try records(content, count: 2) == expected)
    }

    @Test("Malformed records are rejected", arguments: ["a", "a,b,c", "a,b,", "\"a,b", "\"a\"x,b", "a,\"b\" "])
    func malformedRecords(content: String) {
        #expect(throws: LSError.self) { try records(content, count: 2) }
    }

    @Test("Stop times decode quoted and padded values, and reject a bad sequence")
    func stopTimeValues() throws {
        let header = "\"trip_id\",\"arrival_time\",\"stop_id\",\"stop_sequence\",\"stop_headsign\",\"pickup_type\",\"shape_dist_traveled\""
        let stopTimes = try StopTimes(from: "\(header)\n\"T\",\"25:30:00\",\"S\",\"7\",\"Gare \"\"Nord\"\"\",\"1\",\"0.5\"\nT, 08:00:00 ,S, 8 ,,,", timeZone: .gmt).stopTimes
        #expect(stopTimes.map(\.stopSequenceNumber) == [7, 8])
        #expect(stopTimes.map(\.stopHeadingSign) == ["Gare \"Nord\"", nil])
        #expect(stopTimes.map(\.pickupType) == [1, nil])
        #expect(stopTimes.map(\.distanceTraveledForShape) == [0.5, nil])
        #expect(stopTimes[0].arrival == GTFSDateParsing.referenceMidnight(in: .gmt)?.addingTimeInterval(91_800))
        #expect(stopTimes[1].arrival == GTFSDateParsing.referenceMidnight(in: .gmt)?.addingTimeInterval(28_800))

        for sequence in ["", "-1", "x", "99999999999999999999"] {
            #expect(throws: (any Error).self) {
                try StopTimes(from: "trip_id,stop_sequence\nT,\(sequence)", timeZone: .gmt)
            }
        }
    }

    @Test("Shapes decode coordinates, and reject invalid ones")
    func shapeValues() throws {
        let header = "shape_id,shape_pt_lat,shape_pt_lon,shape_pt_sequence,shape_dist_traveled"
        let points = try Shapes(from: "\(header)\nX,48.8584,-2.2945,1,\nX,, ,2,1.5").points
        #expect(points.map(\.latitude) == [48.8584, nil])
        #expect(points.map(\.longitude) == [-2.2945, nil])
        #expect(points.map(\.distanceTraveled) == [nil, 1.5])
        #expect(throws: (any Error).self) { try Shapes(from: "\(header)\nX,north,2,1,") }
    }

    @Test("Row identifiers are unique within and between files")
    func identifiers() {
        var first = RowIdentifiers(), second = RowIdentifiers()
        let ids = (0..<70_000).map { _ in first.next() } + (0..<10).map { _ in second.next() }
        #expect(Set(ids).count == ids.count)
    }
}
