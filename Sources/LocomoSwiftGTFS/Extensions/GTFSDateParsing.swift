//
//  GTFSDateParsing.swift
//  LocomoSwift
//
//  Integer-based parsing for GTFS `Time` and `Date` fields. A `DateFormatter`
//  per field dominated feed loading time, and rejected times past midnight.
//

import Foundation

enum GTFSDateParsing {

    /// Parses a GTFS `Time` (`H:MM:SS` or `HH:MM:SS`) into seconds since the
    /// start of the service day.
    ///
    /// Hours may exceed 23: GTFS writes a 1:30 AM stop belonging to the
    /// previous service day as `25:30:00`. Unpadded minutes and seconds are
    /// tolerated, as some producers omit the leading zero.
    static func secondsSinceMidnight(_ string: String) -> Int? {
        let parts = string.trimmingCharacters(in: .whitespaces)
            .utf8.split(separator: UInt8(ascii: ":"), omittingEmptySubsequences: false)
        guard parts.count == 3,
              (1...3).contains(parts[0].count),
              (1...2).contains(parts[1].count), (1...2).contains(parts[2].count),
              let hours = unsignedInteger(parts[0]),
              let minutes = unsignedInteger(parts[1]), minutes < 60,
              let seconds = unsignedInteger(parts[2]), seconds < 60
        else { return nil }
        return hours * 3600 + minutes * 60 + seconds
    }

    /// Midnight on 2000-01-01, the reference day used for ``StopTime`` dates.
    static func referenceMidnight(in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: 2000, month: 1, day: 1))
    }

    /// Parses a GTFS `Date` (`YYYYMMDD`) as midnight in the current time zone.
    static func date(_ string: String) -> Date? {
        let digits = Array(string.trimmingCharacters(in: .whitespaces).utf8)
        guard digits.count == 8,
              let year = unsignedInteger(digits[0..<4]),
              let month = unsignedInteger(digits[4..<6]), (1...12).contains(month),
              let day = unsignedInteger(digits[6..<8]), day >= 1,
              day <= daysIn(month: month, year: year)
        else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static let calendar = Calendar(identifier: .gregorian)

    private static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    private static func unsignedInteger<Bytes: Collection>(_ bytes: Bytes) -> Int?
    where Bytes.Element == UInt8 {
        guard !bytes.isEmpty else { return nil }
        var value = 0
        for byte in bytes {
            guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
            value = value * 10 + Int(byte - UInt8(ascii: "0"))
        }
        return value
    }
}
