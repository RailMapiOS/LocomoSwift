//
//  ServiceDayTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import LocomoSwiftGTFS

@Suite("Service Days")
struct ServiceDayTests {

    private let paris = TimeZone(identifier: "Europe/Paris")!

    // MARK: Times

    @Test("Times are written like in GTFS and compare in order")
    func times() throws {
        #expect(ServiceTime("8:5:9")?.description == "08:05:09")
        #expect(ServiceTime(hour: 25, minute: 30).description == "25:30:00")
        #expect(ServiceTime(seconds: -1) == ServiceTime(seconds: 0))
        #expect(ServiceTime(hour: 25, minute: 30) > ServiceTime(hour: 23, minute: 59, second: 59))
        let time = ServiceTime(hour: 100, minute: 2, second: 3)
        #expect(time.hour == 100 && time.minute == 2 && time.second == 3)
        #expect(ServiceTime(time.description) == time)
    }

    @Test("A time on a day gives the right moment, in winter, in summer, and when the clocks change", arguments: [
        ("20260115", "08:00:00", "2026-01-15T07:00:00Z"),
        ("20260715", "08:00:00", "2026-07-15T06:00:00Z"),
        ("20260715", "25:30:00", "2026-07-15T23:30:00Z"),
        // Clocks go forward at 2 AM on March 29, and back at 3 AM on October 25.
        ("20260329", "08:00:00", "2026-03-29T06:00:00Z"),
        ("20260328", "26:30:00", "2026-03-29T01:30:00Z"),
        ("20261025", "08:00:00", "2026-10-25T07:00:00Z"),
    ])
    func moments(day: String, time: String, expected: String) throws {
        let date = try #require(ServiceTime(time)).date(on: #require(ServiceDate(day)), in: paris)
        #expect(date == ISO8601DateFormatter().date(from: expected))
    }

    // MARK: Days

    @Test("Days agree with Calendar over four centuries", arguments: [
        "Europe/Paris", "America/New_York", "Australia/Lord_Howe", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Asia/Kolkata",
    ])
    func days(zone: String) throws {
        let timeZone = try #require(TimeZone(identifier: zone))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let first = try #require(ServiceDate(year: 1901, month: 1, day: 1))
        for offset in stride(from: 0, to: 146_097, by: 97) {
            let day = first.advanced(by: offset)
            let noon = try #require(calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)))
            #expect(calendar.dateComponents([.year, .month, .day], from: noon) == DateComponents(year: day.year, month: day.month, day: day.day))
            #expect(day.start(in: timeZone) == noon.addingTimeInterval(-43_200))
            #expect(ServiceDate(noon, in: timeZone) == day)
            #expect(calendar.component(.weekday, from: noon) == (day.weekday.rawValue + 1) % 7 + 1)
            #expect(ServiceDate(day.description) == day)
            #expect(first.distance(to: day) == offset)
        }
    }

    @Test("Days form ranges")
    func ranges() throws {
        let start = try #require(ServiceDate("20240227")), end = try #require(ServiceDate("20240302"))
        #expect((start...end).map(\.description) == ["20240227", "20240228", "20240229", "20240301", "20240302"])
        #expect(ServiceDate(year: 2026, month: 2, day: 29) == nil)
        #expect(ServiceDate("00010101")?.description == "00010101")
    }

    @Test("Times and days are encoded as GTFS writes them")
    func coding() throws {
        struct Passage: Codable, Equatable { var day: ServiceDate, time: ServiceTime }
        let passage = Passage(day: try #require(ServiceDate("20260115")), time: ServiceTime(hour: 25, minute: 30))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(passage)
        #expect(String(decoding: data, as: UTF8.self) == #"{"day":"20260115","time":"25:30:00"}"#)
        #expect(try JSONDecoder().decode(Passage.self, from: data) == passage)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([ServiceTime].self, from: Data(#"["8h05"]"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([ServiceDate].self, from: Data(#"["20260230"]"#.utf8)) }
    }

    // MARK: Services

    @Test("Active services combine weekly patterns and exceptions", arguments: [
        ("20260105", ["WEEK"]),            // Monday
        ("20260110", ["END"]),             // Saturday
        ("20260106", ["END"]),             // Tuesday: WEEK removed, END added
        ("20260107", ["ONCE", "WEEK"]),    // only in calendar_dates.txt
        ("20251231", []), ("20260201", []), // out of the period
        ("20260131", ["END"]),             // last day included
    ])
    func activeServices(day: String, expected: [String]) throws {
        let feed = Feed(
            calendarDates: try CalendarDates(from: """
            service_id,date,exception_type
            WEEK,20260106,2
            END,20260106,1
            ONCE,20260107,1
            """),
            serviceCalendars: try ServiceCalendars(from: """
            service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
            WEEK,1,1,1,1,1,0,0,20260101,20260131
            END,0,0,0,0,0,1,1,20260101,20260131
            """)
        )
        #expect(try feed.activeServices(on: #require(ServiceDate(day))).sorted() == expected)
    }

    // MARK: Memory

    @Test("The rows of large files stay compact")
    func sizes() {
        #expect(MemoryLayout<StopTime>.stride == 88)
        #expect(MemoryLayout<ShapePoint>.stride == 48)
        #expect(MemoryLayout<CalendarDate>.stride == 24)
    }
}
