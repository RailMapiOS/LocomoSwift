//
//  IncompleteFeedTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import ZIPFoundation
@testable import LocomoSwiftGTFS

@Suite("Incomplete Feeds")
struct IncompleteFeedTests {

    /// Loads the mini feed after `change`, from a folder and from a ZIP file,
    /// and checks that both give the same result.
    private func load(
        mode: Feed.LoadingMode = .lenient, _ change: (URL) throws -> Void
    ) async throws -> Feed {
        let folder = try Fixtures.makeTempCopyOfMiniGTFS()
        let zip = folder.appendingPathExtension("zip")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: zip)
        }
        try change(folder)
        try FileManager.default.zipItem(at: folder, to: zip, shouldKeepParent: false)

        let feed = try await Feed(contentsOfURL: folder, mode: mode)
        let zipped = try await Feed(contentsOfURL: zip, mode: mode)
        #expect(zipped.issues == feed.issues)
        #expect(zipped.stopTimes?.stopTimes == feed.stopTimes?.stopTimes)
        #expect(zipped.stops?.stops == feed.stops?.stops)
        return feed
    }

    private func write(_ text: String, to name: String, in folder: URL) throws {
        try Data(text.utf8).write(to: folder.appendingPathComponent(name))
    }

    @Test("Strict mode rejects a row or a file without identifiers", arguments: [
        ("shapes", "shape_id,shape_pt_lat,shape_pt_lon,shape_pt_sequence\n,43.6,3.87,1\n"),
        ("trips", "route_id,service_id\nR1,S1\n"),
    ])
    func strictRequiresIdentifiers(name: String, content: String) async throws {
        #expect(try await !load { try write(content, to: "\(name).txt", in: $0) }.issues.isEmpty)
        await #expect(throws: (any Error).self) {
            try await load(mode: .strict) { try write(content, to: "\(name).txt", in: $0) }
        }
    }

    // MARK: Files

    @Test("A complete feed has no issues")
    func completeFeed() async throws {
        #expect(try await load { _ in }.issues.isEmpty)
        #expect(try await load(mode: .strict) { _ in }.issues.isEmpty)
    }

    @Test("Any one file can be missing or empty", arguments: ["agency", "routes", "stops", "trips", "stop_times"])
    func missingFile(name: String) async throws {
        let missing = try await load { try FileManager.default.removeItem(at: $0.appendingPathComponent("\(name).txt")) }
        #expect(missing.issues.map(\.description) == ["\(name).txt: missingFile"])

        let empty = try await load { try write("", to: "\(name).txt", in: $0) }
        #expect(empty.issues.map(\.description) == ["\(name).txt: missingFile"])

        await #expect(throws: (any Error).self) {
            try await load(mode: .strict) { try FileManager.default.removeItem(at: $0.appendingPathComponent("\(name).txt")) }
        }
    }

    @Test("Without an agency, stop times are in GMT")
    func missingAgency() async throws {
        let feed = try await load { try FileManager.default.removeItem(at: $0.appendingPathComponent("agency.txt")) }
        let first = try #require(feed.stopTimes?.stopTimes.first)
        #expect(first.timeZone.secondsFromGMT() == 0)
        #expect(first.arrival == GTFSDateParsing.referenceMidnight(in: .gmt)?.addingTimeInterval(8 * 3600))
    }

    @Test("A folder or archive without anything usable is an error")
    func nothingUsable() async throws {
        await #expect(throws: LSError.self) {
            try await load { folder in
                for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                    try write("<html>Not found</html>", to: name, in: folder)
                }
            }
        }
        let page = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).zip")
        try Data("<html>Not found</html>".utf8).write(to: page)
        defer { try? FileManager.default.removeItem(at: page) }
        await #expect(throws: LSError.self) { try await Feed(contentsOfURL: page) }
        await #expect(throws: LSError.self) { try await Feed(contentsOfURL: page.appendingPathExtension("missing")) }
    }

    @Test("File names may be capitalized, nested, or next to macOS metadata")
    func fileNames() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let zip = root.appendingPathExtension("zip")
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: zip)
        }
        let nested = root.appendingPathComponent("export/gtfs"), metadata = root.appendingPathComponent("__MACOSX")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        for name in ["agency", "routes", "stops", "trips", "stop_times", "calendar_dates"] {
            let source = Fixtures.miniGTFSFolderURL.appendingPathComponent("\(name).txt")
            try FileManager.default.copyItem(at: source, to: nested.appendingPathComponent("\(name.uppercased()).TXT"))
            try write("metadata", to: "\(name).txt", in: metadata)
        }
        try FileManager.default.zipItem(at: root, to: zip, shouldKeepParent: false)
        for url in [nested, zip] {
            let feed = try await Feed(contentsOfURL: url)
            #expect(feed.issues.isEmpty)
            #expect(feed.stopTimes?.stopTimes.count == 6)
        }
    }

    @Test("A corrupted file does not take the rest of the archive with it")
    func corruptedEntry() async throws {
        let folder = try Fixtures.makeTempCopyOfMiniGTFS()
        let zip = folder.appendingPathExtension("zip")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: zip)
        }
        // Stored without compression, so that its text can be found and altered.
        try FileManager.default.zipItem(at: folder, to: zip, shouldKeepParent: false, compressionMethod: .none)
        var data = try Data(contentsOf: zip)
        let range = try #require(data.range(of: Data("S2,Bravo".utf8)))
        data.replaceSubrange(range, with: Data("S2,Brxvo".utf8))
        try data.write(to: zip)

        let feed = try await Feed(contentsOfURL: zip)
        #expect(feed.issues.map(\.description) == ["stops.txt: unreadableFile"])
        #expect(feed.stops == nil)
        #expect(feed.stopTimes?.stopTimes.count == 6)
        await #expect(throws: (any Error).self) { try await Feed(contentsOfURL: zip, mode: .strict) }
    }

    @Test("Other text encodings are converted", arguments: [String.Encoding.isoLatin1, .windowsCP1252, .utf16])
    func encodings(encoding: String.Encoding) async throws {
        let text = "stop_id,stop_name,stop_lat,stop_lon\nS1,Évry,48,2"
        let feed = try await load {
            try #require(text.data(using: encoding)).write(to: $0.appendingPathComponent("stops.txt"))
        }
        #expect(feed.stops?.stops.map(\.name) == ["Évry"])
        #expect(feed.issues.map(\.description) == ["stops.txt: invalidEncoding"])
    }

    @Test("A few broken bytes do not change the other characters of a UTF-8 file")
    func brokenUTF8() throws {
        var log = FeedIssueLog(file: "stops.txt", mode: .lenient)
        #expect(try FeedLoader.text(from: Data("Évry,".utf8) + [0xC3] + Data(",b".utf8), &log) == "Évry,\u{FFFD},b")
        #expect(log.issues.count == 1)
    }

    // MARK: Rows

    @Test("Only the damaged rows are left out, and their line is given")
    func damagedRows() async throws {
        let feed = try await load {
            try write([
                "stop_id,stop_name,stop_lat,stop_lon,stop_url",
                "S1,Alpha,48.1,2.1,",           // valid
                "S2,\"Bravo,48.2,2.2,",         // unterminated quote
                "S3,Charlie,48.3,2.3",          // last field left out
                "S4,Delta,48.4,2.4,,",          // extra comma
                "S5,Echo, Paris,48.5,2.5,",     // unquoted comma: shifted fields
                ",Foxtrot,48.6,2.6,",           // no identifier
                "S7",                           // cut short
                "S8,\"Hotel \"Nord\"\",48.8,2.8,", // unescaped quotes
                "S9,\"India\n(quay)\",49,3,",   // valid, on two lines
                "S10,Juliet,north,4,",          // invalid value
            ].joined(separator: "\r\n"), to: "stops.txt", in: $0)
        }
        #expect(feed.stops?.stops.map(\.stopID) == ["S1", "S3", "S4", "S9", "S10"])
        #expect(feed.stops?.stops.map(\.latitude) == [48.1, 48.3, 48.4, 49, nil])
        #expect(feed.issues.map(\.description) == [
            "stops.txt:3: skippedRow (4 times)",
            "stops.txt:4: unevenRow (2 times)",
            "stops.txt:6: invalidValue stop_lat \"Paris\" (2 times)",
            "stops.txt:7: skippedRow stop_id",
        ])
    }

    @Test("A stray quote does not hide the rows up to the next quote")
    func strayQuote() async throws {
        let feed = try await load {
            try write("stop_id,stop_name,stop_lat,stop_lon\nS1,\"A,1,1\nS2,B,2,2\nS3,C,3,3\nS4,\"D\",4,4", to: "stops.txt", in: $0)
        }
        #expect(feed.stops?.stops.map(\.stopID) == ["S2", "S3", "S4"])
    }

    @Test("Without the column that identifies its rows, a file is ignored")
    func missingColumns() async throws {
        let feed = try await load {
            try write("stop_name,stop_lat,stop_lon\nAlpha,48,2", to: "stops.txt", in: $0)
            try write("trip_id,route_id\nT1,R1", to: "trips.txt", in: $0)
        }
        #expect(feed.stops?.stops.isEmpty == true)
        #expect(feed.trips?.trips.map(\.tripID) == ["T1"])
        #expect(feed.issues.map(\.description) == ["stops.txt: missingColumn stop_id", "trips.txt: missingColumn service_id"])
    }

    @Test("Invalid values become nil or a default")
    func invalidValues() async throws {
        let feed = try await load {
            try write("route_id,route_type,route_color\nR1,9999,red\nR2,,FF0000", to: "routes.txt", in: $0)
            try write("service_id,date,exception_type\nA,20260101,1\nA,soon,1\nA,20260102,1", to: "calendar_dates.txt", in: $0)
            try write("agency_name,agency_url,agency_timezone\nA,https://a.fr,Paris\nB,https://b.fr,Europe/Paris", to: "agency.txt", in: $0)
        }
        #expect(feed.routes?.routes.map(\.type) == [.bus, .bus])
        #expect(feed.routes?.routes.map { $0.color == nil } == [true, false])
        #expect(feed.calendarDates?.dates.map(\.date) == ["20260101", "20260102"].map { GTFSDateParsing.date($0) })
        // The time zone comes from the other agency.
        #expect(feed.agencies?.map(\.timeZone.identifier) == ["Europe/Paris", "Europe/Paris"])
        #expect(feed.stopTimes?.stopTimes.first?.timeZone.identifier == "Europe/Paris")
        #expect(feed.issues.map(\.description) == [
            "agency.txt:2: invalidValue agency_timezone \"Paris\"",
            "routes.txt:2: invalidValue route_type \"9999\" (2 times)",
            "routes.txt:2: invalidValue route_color \"red\"",
            "calendar_dates.txt:3: skippedRow date \"soon\"",
        ])
    }

    @Test("Stops keep their order when sequence numbers are missing")
    func missingSequences() async throws {
        let header = "trip_id,arrival_time,departure_time,stop_id"
        let withoutColumn = try await load {
            try write("\(header)\nT1,08:00:00,,S1\nT1,08:10:00,,S2\nT2,09:00:00,,S1", to: "stop_times.txt", in: $0)
        }
        #expect(withoutColumn.stopTimes?.stopTimes.map(\.stopSequenceNumber) == [0, 1, 0])

        let withGaps = try await load {
            try write("\(header),stop_sequence\nT1,08:00:00,,S1,5\nT1,later,,S2,x\nT2,09:00:00,,S1,", to: "stop_times.txt", in: $0)
        }
        #expect(withGaps.stopTimes?.stopTimes.map(\.stopSequenceNumber) == [5, 6, 0])
        #expect(withGaps.stopTimes?.stopTimes[1].arrival == nil)
        #expect(FeedIndex(withGaps).stopTimes(forTrip: "T1").map(\.stopID) == ["S1", "S2"])
        #expect(withGaps.issues.map(\.description) == [
            "stop_times.txt:3: invalidValue arrival_time \"later\"",
            "stop_times.txt:3: invalidValue stop_sequence \"x\" (2 times)",
        ])
    }

    // MARK: Reader

    @Test("Random files are read like the reference parser reads them")
    func randomFiles() throws {
        var random = SystemRandomNumberGenerator()
        let pieces = ["a", "é", "東", " ", "12", ":", ".", "long enough to be shared", "\"\"", ",", "\n", "\r\n"]
        for _ in 0..<2_000 {
            let count = Int.random(in: 1...6, using: &random)
            let content = (0..<Int.random(in: 1...8, using: &random)).map { _ in
                (0..<count).map { column in
                    let text = (0..<Int.random(in: 0...5, using: &random)).map { _ in pieces.randomElement(using: &random)! }
                    let isQuoted = column == 0 || Bool.random(using: &random)
                    return isQuoted ? "\"\(text.joined())\"" : text.filter { !",\"\"\r\n".contains($0) }.joined()
                }.joined(separator: ",")
            }.joined(separator: ["\n", "\r\n", "\r"].randomElement(using: &random)!)
            let expected = try content.splitRecords().map { try String($0).readRecord() }

            var copy = content
            let found = try copy.withUTF8 { bytes in
                let values = CSVByteReader(bytes)
                var reader = values, pool = StringPool(), records: [[String]] = []
                while reader.advanceToNextRecord() {
                    var record: [String] = []
                    try reader.readRecord { _, field in record.append(pool.string(field, in: values)) }
                    records.append(record)
                }
                return records
            }
            #expect(found == expected, "\(content.debugDescription)")
        }
    }

    @Test("Shared strings are never mixed up")
    func stringPool() {
        let words = (0..<3_000).map { "a rather long identifier \($0 % 1_000)" }
        var content = words.joined(separator: ",")
        let found = content.withUTF8 { bytes in
            let values = CSVByteReader(bytes)
            var reader = values, pool = StringPool(), found: [String] = []
            _ = try? reader.readRecord { _, field in found.append(pool.string(field, in: values)) }
            return found
        }
        #expect(found == words)
    }
}
