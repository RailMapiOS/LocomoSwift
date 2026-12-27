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
    /// First day of service, at midnight in the current time zone.
    public var startDate: Date
    /// Last day of service (inclusive), at midnight in the current time zone.
    public var endDate: Date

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
        startDate: Date,
        endDate: Date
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

    init(from record: String, using headers: [ServiceCalendarField]) throws {
        let fields = try record.readRecord()
        guard fields.count == headers.count else { throw LSError.headerRecordMismatch }

        var values: [ServiceCalendarField: String] = [:]
        for (header, field) in zip(headers, fields) where header != .nonstandard {
            values[header] = field.trimmingCharacters(in: .whitespaces)
        }

        func runs(on day: ServiceCalendarField) throws -> Bool {
            switch values[day] {
            case "1": return true
            case "0": return false
            case nil: throw LSError.missingRequiredFields
            default: throw LSError.invalidFieldType
            }
        }
        func date(_ field: ServiceCalendarField) throws -> Date {
            guard let value = values[field] else { throw LSError.missingRequiredFields }
            guard let date = GTFSDateParsing.date(value) else { throw LSError.invalidFieldType }
            return date
        }

        guard let serviceID = values[.serviceID] else { throw LSError.missingRequiredFields }
        self.init(
            serviceID: serviceID,
            monday: try runs(on: .monday),
            tuesday: try runs(on: .tuesday),
            wednesday: try runs(on: .wednesday),
            thursday: try runs(on: .thursday),
            friday: try runs(on: .friday),
            saturday: try runs(on: .saturday),
            sunday: try runs(on: .sunday),
            startDate: try date(.startDate),
            endDate: try date(.endDate)
        )
    }
}

// MARK: - ServiceCalendars

/// The weekly service patterns parsed from a GTFS `calendar.txt` file.
public struct ServiceCalendars: Identifiable, Sendable {
    public let id = UUID()
    public var headerFields: [ServiceCalendarField] = []
    public var calendars: [ServiceCalendar] = []

    public init(_ calendars: [ServiceCalendar]) {
        self.calendars = calendars
    }

    /// Initializes from a CSV string.
    public init(from content: String) throws {
        let records = content.splitRecords()
        guard let header = records.first else { return }
        headerFields = try String(header).readHeader()
        calendars = try records.dropFirst().map {
            try ServiceCalendar(from: String($0), using: headerFields)
        }
    }

    /// Initializes from a GTFS file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension ServiceCalendars: Sequence {
    public func makeIterator() -> IndexingIterator<[ServiceCalendar]> {
        calendars.makeIterator()
    }
}
