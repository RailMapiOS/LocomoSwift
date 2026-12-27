//
//  FeedRobustnessTests.swift
//  LocomoSwiftTests
//
//  Valid GTFS that earlier versions rejected or silently dropped.
//

import Foundation
import Testing
import LocomoSwift
@testable import LocomoSwiftGTFS

@Suite("Feed Robustness")
struct FeedRobustnessTests {
    private let paris = TimeZone(identifier: "Europe/Paris")!
    private let stopTimesHeader = "trip_id,arrival_time,departure_time,stop_id,stop_sequence"

    // MARK: CSV

    @Test("Quoted fields keep escaped quotes, commas, and line breaks")
    func quotedFields() throws {
        let stops = try Stops(from: "stop_id,stop_name\r\nS1,\"Gare \"\"du Nord\"\", Paris\"\r\nS2,\"Two\nlines\"\r\nS3,\"\"\r\n")
        #expect(stops.map(\.name) == ["Gare \"du Nord\", Paris", "Two\nlines", nil])
    }

    @Test("A quote inside an unquoted field does not swallow the following records")
    func strayQuote() throws {
        let stops = try Stops(from: "stop_id,stop_name\nS1,Quai 5\" nord\nS2,Bravo\n")
        #expect(stops.map(\.name) == ["Quai 5\" nord", "Bravo"])
    }

    @Test("A UTF-8 byte order mark does not hide the first column")
    func byteOrderMark() throws {
        let stops = try Stops(from: "\u{FEFF}stop_id,stop_name\nS1,Évry\n")
        #expect(stops.map(\.stopID) == ["S1"])
    }

    @Test("Blank lines and every line ending style are accepted", arguments: ["\n", "\r\n", "\r"])
    func lineEndings(newline: String) {
        #expect("a,b\(newline)\(newline)c,d\(newline)".splitRecords() == ["a,b", "c,d"])
    }

    // MARK: Stop times

    @Test("Times map to the reference day, rolling over after midnight", arguments: [
        ("08:05:09", 29_109), ("8:05:09", 29_109), ("8:5:9", 29_109), ("00:00:00", 0),
        ("24:00:00", 86_400), ("25:30:00", 91_800),
    ])
    func times(raw: String, seconds: Int) throws {
        let stopTime = try #require(try StopTimes(from: "\(stopTimesHeader)\nT,\(raw),\(raw),S,1", timeZone: paris).stopTimes.first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = paris
        let midnight = try #require(calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)))
        #expect(stopTime.arrival == midnight.addingTimeInterval(TimeInterval(seconds)))
        #expect(stopTime.departure == stopTime.arrival)
    }

    @Test("Missing or malformed times are nil", arguments: ["", "8h05", "08:60:00", "08:05", "-1:00:00"])
    func invalidTimes(raw: String) {
        #expect(GTFSDateParsing.secondsSinceMidnight(raw.utf8) == nil)
    }

    @Test("Unknown columns are ignored and optional columns are decoded")
    func stopTimeColumns() throws {
        let csv = "\(stopTimesHeader),shape_dist_traveled,timepoint,local_zone_id\nT,08:00:00,08:00:00,S,1,12.5,1,Z\nT,09:00:00,09:00:00,S,2,,,"
        let stopTimes = try StopTimes(from: csv, timeZone: paris).stopTimes
        #expect(stopTimes.map(\.distanceTraveledForShape) == [12.5, nil])
        #expect(stopTimes.map(\.timePointType) == [1, nil])
        #expect(stopTimes[0] != stopTimes[1], "a loop trip visits the same stop twice")
    }

    @Test("The bundled SNCF export loads with every stop time dated")
    func sncfExport() async throws {
        let feed = try await Feed(contentsOfURL: try #require(Fixtures.sncfZipURL))
        let stopTimes = try #require(feed.stopTimes?.stopTimes)
        #expect(stopTimes.count == 22_604)
        #expect(stopTimes.allSatisfy { $0.arrival != nil && $0.departure != nil })
    }

    // MARK: Stops and routes

    @Test("Stops decode location type and accessibility, and compare equal to themselves")
    func stopFields() throws {
        let stop = try #require(try Stops(from: "stop_id,stop_lat,stop_lon,location_type,wheelchair_boarding\nS1,48.8,2.3,1,2").stops.first)
        #expect(stop.locationType == .station)
        #expect(stop.accessibility == Accessibility.none)
        #expect(stop == stop)
    }

    @Test("Extended route types map to a basic type and keep their code", arguments: [
        ("2", RouteType.rail), ("109", .rail), ("200", .bus), ("401", .subway), ("405", .monorail),
        ("700", .bus), ("800", .trolleybus), ("900", .tram), ("1000", .ferry), ("1300", .aerial),
        ("1400", .funicular), ("1500", .bus),
    ])
    func routeTypes(raw: String, expected: RouteType) throws {
        let route = try #require(try Routes(from: "route_id,route_type\nR,\(raw)").routes.first)
        #expect(route.type == expected)
        #expect(route.rawType == UInt(raw))
    }

    @Test("A meaningless route type is still an error", arguments: ["", "42", "1800", "bus"])
    func invalidRouteTypes(raw: String) {
        #expect(throws: (any Error).self) { try Routes(from: "route_id,route_type\nR,\(raw)") }
    }

    // MARK: Calendars

    @Test("GTFS dates reject impossible days")
    func dates() throws {
        let leapDay = try #require(GTFSDateParsing.date("20240229"))
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour], from: leapDay)
        #expect(components == DateComponents(year: 2024, month: 2, day: 29, hour: 0))
        for invalid in ["20230229", "20241301", "20240100", "2024-1-1", "", "2024010"] {
            #expect(GTFSDateParsing.date(invalid) == nil)
        }
    }

    private let calendarCSV = """
    service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
    WEEK,1,1,1,1,1,0,0,20260101,20261231
    """

    @Test("calendar.txt decodes weekdays and the service period")
    func serviceCalendar() throws {
        let week = try #require(try ServiceCalendars(from: calendarCSV).calendars.first)
        #expect(week.serviceID == "WEEK")
        #expect([week.monday, week.tuesday, week.wednesday, week.thursday, week.friday, week.saturday, week.sunday]
                == [true, true, true, true, true, false, false])
        #expect(week.startDate == GTFSDateParsing.date("20260101"))
        #expect(week.endDate == GTFSDateParsing.date("20261231"))
    }

    @Test("calendar.txt rejects missing columns and invalid values", arguments: [
        "service_id,monday\nWEEK,1",
        "service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date\nW,2,1,1,1,1,0,0,20260101,20261231",
    ])
    func invalidServiceCalendar(csv: String) {
        #expect(throws: LSError.self) { try ServiceCalendars(from: csv) }
    }

    @Test("A folder needs calendar.txt or calendar_dates.txt, not both")
    func calendarFiles() async throws {
        let dir = try Fixtures.makeTempCopyOfMiniGTFS()
        defer { try? FileManager.default.removeItem(at: dir) }
        let calendarURL = dir.appendingPathComponent("calendar.txt")
        try calendarCSV.write(to: calendarURL, atomically: true, encoding: .utf8)

        let both = try await Feed(contentsOfURL: dir)
        #expect(both.serviceCalendars?.calendars.count == 1)
        #expect(both.calendarDates?.dates.count == 2)

        try FileManager.default.removeItem(at: dir.appendingPathComponent("calendar_dates.txt"))
        let calendarOnly = try await Feed(contentsOfURL: dir)
        #expect(calendarOnly.serviceCalendars?.calendars.count == 1)
        #expect(calendarOnly.calendarDates == nil)

        try FileManager.default.removeItem(at: calendarURL)
        await #expect(throws: (any Error).self) { try await Feed(contentsOfURL: dir, mode: .strict) }
        #expect(try await Feed(contentsOfURL: dir).issues.map(\.description) == ["calendar.txt: missingFile"])
    }
}
