//
//  ServiceDate.swift
//  LocomoSwift
//

import Foundation

/// A calendar day, without a time or a time zone.
///
/// ```swift
/// let today = ServiceDate(.now, in: agency.timeZone)
/// let newYear = ServiceDate("20270101")
/// ```
public struct ServiceDate: Hashable, Sendable {
    /// Days since 1970-01-01, in the Gregorian calendar.
    private let dayNumber: Int32

    private init(dayNumber: Int) {
        self.dayNumber = Int32(clamping: dayNumber)
    }

    /// Creates a day, or returns `nil` if it does not exist, like February 30.
    public init?(year: Int, month: Int, day: Int) {
        guard (0...9999).contains(year), (1...12).contains(month), day >= 1 else { return nil }
        let date = ServiceDate(dayNumber: Self.dayNumber(year: year, month: month, day: day))
        guard date.components == (year, month, day) else { return nil }
        self = date
    }

    /// The day it is at a given moment, in a time zone.
    public init(_ date: Date, in timeZone: TimeZone) {
        let seconds = date.timeIntervalSince1970 + TimeInterval(timeZone.secondsFromGMT(for: date))
        self.init(dayNumber: Int((seconds / 86_400).rounded(.down)))
    }

    /// Stands for a value that is about to be read.
    static let placeholder = ServiceDate(dayNumber: 0)

    public var year: Int { components.year }
    public var month: Int { components.month }
    public var day: Int { components.day }

    public var weekday: Weekday {
        // 1970-01-01 was a Thursday.
        Weekday(rawValue: ((Int(dayNumber) + 3) % 7 + 7) % 7)!
    }

    public enum Weekday: Int, CaseIterable, Hashable, Sendable {
        case monday, tuesday, wednesday, thursday, friday, saturday, sunday
    }

    /// The start of the service day: noon minus 12 hours.
    ///
    /// This is midnight, except on the days when the clocks change.
    public func start(in timeZone: TimeZone) -> Date {
        let noon = TimeInterval(dayNumber) * 86_400 + 43_200
        // The offset at noon is needed to know when noon is: try the one at noon GMT first.
        let guess = noon - TimeInterval(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: noon)))
        let offset = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: guess))
        return Date(timeIntervalSince1970: noon - TimeInterval(offset) - 43_200)
    }

    // MARK: Conversions
    // See https://howardhinnant.github.io/date_algorithms.html. Years start in
    // March, so that February 29 is the last day of one.

    private static func dayNumber(year: Int, month: Int, day: Int) -> Int {
        let year = month <= 2 ? year - 1 : year
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    private var components: (year: Int, month: Int, day: Int) {
        let days = Int(dayNumber) + 719_468
        let era = (days >= 0 ? days : days - 146_096) / 146_097
        let dayOfEra = days - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * shiftedMonth + 2) / 5 + 1)
    }
}

extension ServiceDate: Strideable {
    /// The day a number of days later, or earlier if negative.
    public func advanced(by days: Int) -> ServiceDate {
        ServiceDate(dayNumber: Int(dayNumber) + days)
    }

    /// The number of days until another day.
    public func distance(to other: ServiceDate) -> Int {
        Int(other.dayNumber) - Int(dayNumber)
    }
}

// MARK: - Text

extension ServiceDate: LosslessStringConvertible {
    /// Reads a GTFS date, `YYYYMMDD`.
    public init?(_ description: String) {
        let text = description.trimmingCharacters(in: .whitespaces)
        guard text.utf8.count == 8, text.utf8.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }),
              let number = Int(text)
        else { return nil }
        self.init(number: number)
    }

    /// Reads a date written as a number: 20270101.
    init?(number: Int) {
        self.init(year: number / 10_000, month: number / 100 % 100, day: number % 100)
    }

    /// The day as written in GTFS: `20270101`.
    public var description: String {
        let (year, month, day) = components
        let digits = String(year * 10_000 + month * 100 + day)
        return String(repeating: "0", count: max(0, 8 - digits.count)) + digits
    }
}

extension ServiceDate: Codable {
    /// Reads a GTFS date, such as `"20270101"`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let date = ServiceDate(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a date such as 20270101")
        }
        self = date
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
