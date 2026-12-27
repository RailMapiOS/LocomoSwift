//
//  ServiceCalendar.swift
//  LocomoSwift
//

import Foundation

// MARK: ServiceCalendarField

/// Enum for `calendar.txt` file fields.
public enum ServiceCalendarField: String, Hashable, Sendable {
    case serviceID = "service_id"
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday
    case sunday
    case startDate = "start_date"
    case endDate = "end_date"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard
}

// MARK: - ServiceCalendar

/// A weekly service pattern: the weekdays a service runs, between two dates.
///
/// Exceptions to the pattern live in ``CalendarDates``. Named
/// `ServiceCalendar` to avoid clashing with Foundation's `Calendar`.
public struct ServiceCalendar: Hashable, Identifiable, Sendable {
    /// The GTFS `service_id`, unique within `calendar.txt`.
    public var serviceID: LSID
    public var monday: Bool
    public var tuesday: Bool
    public var wednesday: Bool
    public var thursday: Bool
    public var friday: Bool
    public var saturday: Bool
    public var sunday: Bool
    /// First day of service.
    public var startDate: ServiceDate
    /// Last day of service (inclusive).
    public var endDate: ServiceDate

    public var id: LSID { serviceID }

    public init(
        serviceID: LSID,
        monday: Bool = false,
        tuesday: Bool = false,
        wednesday: Bool = false,
        thursday: Bool = false,
        friday: Bool = false,
        saturday: Bool = false,
        sunday: Bool = false,
        startDate: ServiceDate,
        endDate: ServiceDate
    ) {
        self.serviceID = serviceID
        self.monday = monday
        self.tuesday = tuesday
        self.wednesday = wednesday
        self.thursday = thursday
        self.friday = friday
        self.saturday = saturday
        self.sunday = sunday
        self.startDate = startDate
        self.endDate = endDate
    }

    /// Whether the weekly pattern includes a day, exceptions aside.
    ///
    /// ``Feed/activeServices(on:)`` takes the exceptions into account.
    public func isActive(on day: ServiceDate) -> Bool {
        guard startDate <= day, day <= endDate else { return false }
        switch day.weekday {
        case .monday: return monday
        case .tuesday: return tuesday
        case .wednesday: return wednesday
        case .thursday: return thursday
        case .friday: return friday
        case .saturday: return saturday
        case .sunday: return sunday
        }
    }

    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: ServiceCalendarField, _ values: CSVByteReader, _ log: inout FeedIssueLog
    ) throws {
        func runs() throws -> Bool {
            switch values.trimmed(field) {
            case "1": return true
            case "0": return false
            case let other:
                try log.reject(.invalidValue, column: column.rawValue, value: other)
                return false
            }
        }
        func date() throws -> ServiceDate {
            if let date = values.day(field) { return date }
            if !log.skipsRow {
                try log.reject(.skippedRow, column: column.rawValue, value: values.string(field))
            }
            return .placeholder
        }
        switch column {
        case .serviceID: serviceID = values.trimmed(field)
        case .monday: monday = try runs()
        case .tuesday: tuesday = try runs()
        case .wednesday: wednesday = try runs()
        case .thursday: thursday = try runs()
        case .friday: friday = try runs()
        case .saturday: saturday = try runs()
        case .sunday: sunday = try runs()
        case .startDate: startDate = try date()
        case .endDate: endDate = try date()
        case .nonstandard: break
        }
    }
}

// MARK: - ServiceCalendars

/// The weekly service patterns parsed from a GTFS `calendar.txt` file.
public struct ServiceCalendars: Identifiable, RandomAccessCollection, Sendable {
    public let id = UUID()
    public var headerFields: [ServiceCalendarField] = []
    public var calendars: [ServiceCalendar] = []

    public var startIndex: Int { calendars.startIndex }
    public var endIndex: Int { calendars.endIndex }

    public subscript(index: Int) -> ServiceCalendar {
        get { calendars[index] }
        set { calendars[index] = newValue }
    }

    public init(_ calendars: [ServiceCalendar]) {
        self.calendars = calendars
    }

    /// Initialize service calendars dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "calendar.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        let keys: [ServiceCalendarField] = [.serviceID, .startDate, .endDate]
        let days: [ServiceCalendarField] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
        (headerFields, calendars) = try CSVByteReader.readTable(
            content, keys: keys, expected: days, log: &log,
            makeRow: { ServiceCalendar(serviceID: "", startDate: .placeholder, endDate: .placeholder) },
            assign: { try $0.assign($2, to: $1, $3, &$4) }
        )
        if !log.isLenient, !calendars.isEmpty, let missing = days.first(where: { !headerFields.contains($0) }) {
            try log.reject(.missingColumn, column: missing.rawValue)
        }
    }

    /// Initializes from a GTFS file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension ServiceCalendars {
    public func makeIterator() -> IndexingIterator<[ServiceCalendar]> {
        calendars.makeIterator()
    }
}
