//
//  CalendarDates.swift
//  RailMapAPI
//
//  Created by Jérémie Patot on 27/09/2024.
//

import Foundation

// MARK: CalendarDatesField

/// Enum for `calendar_dates.txt` file fields.
public enum CalendarDatesField: String, Hashable, Sendable {
    case serviceID = "service_id"
    case date = "date"
    case exceptionType = "exception_type"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

// MARK: - CalendarDate

/// What happens to a service on a given date.
public enum ServiceExceptionType: UInt8, Hashable, Codable, Sendable {
    /// The service runs, although its weekly pattern does not say so.
    case added = 1
    /// The service does not run, although its weekly pattern says so.
    case removed = 2
}

/// Represents a service exception for a given date.
public struct CalendarDate: Hashable, Identifiable, Sendable {
    public var serviceID: LSID
    public var date: ServiceDate
    public var exceptionType: ServiceExceptionType

    /// A service, and the day of an exception to it.
    public struct ID: Hashable, Sendable {
        public let serviceID: LSID
        public let date: ServiceDate

        public init(serviceID: LSID, date: ServiceDate) {
            self.serviceID = serviceID
            self.date = date
        }
    }

    public var id: ID { ID(serviceID: serviceID, date: date) }

    public init(serviceID: LSID, date: ServiceDate, exceptionType: ServiceExceptionType) {
        self.serviceID = serviceID
        self.date = date
        self.exceptionType = exceptionType
    }

    fileprivate init() {
        self.init(serviceID: "", date: .placeholder, exceptionType: .added)
    }

    /// Initializes from a GTFS file record.
    public init(from record: String, using headerFields: [CalendarDatesField]) throws {
        self.init()
        var log = FeedIssueLog(file: "calendar_dates.txt", mode: .strict)
        var serviceIDs = StringPool()
        try CSVByteReader.readRecord(record, count: headerFields.count) { index, field, values in
            try assign(field, to: headerFields[index], values, &serviceIDs, &log)
        }
    }

    /// Stores the value of one field.
    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: CalendarDatesField, _ values: CSVByteReader,
        _ serviceIDs: inout StringPool, _ log: inout FeedIssueLog
    ) throws {
        func reject() throws {
            guard !log.skipsRow else { return }
            try log.reject(.skippedRow, column: column.rawValue, value: values.string(field), error: LSError.invalidFieldType)
        }
        switch column {
        case .serviceID: serviceID = serviceIDs.string(field, in: values)
        case .date:
            if let day = values.day(field) { date = day } else { try reject() }
        case .exceptionType:
            let type = values.integer(field).flatMap(UInt8.init(exactly:)).flatMap(ServiceExceptionType.init)
            if let type { exceptionType = type } else { try reject() }
        case .nonstandard: break
        }
    }
}

// MARK: - CalendarDates

/// A collection of service exceptions for different dates.
public struct CalendarDates: Identifiable, RandomAccessCollection, Sendable {
    public var id = UUID()
    public var startIndex: Int { return dates.startIndex }
    public var endIndex: Int { return dates.endIndex }
    
    public var headerFields: [CalendarDatesField] = []
    public var dates: [CalendarDate] = []
    
    public subscript(index: Int) -> CalendarDate {
        return dates[index]
    }
    
    mutating func add(_ date: CalendarDate) {
        dates.append(date)
    }
    
    mutating func remove(_ date: CalendarDate) {
        if let index = dates.firstIndex(of: date) {
            dates.remove(at: index)
        }
    }
    
    init<S: Sequence>(_ sequence: S)
    where S.Iterator.Element == CalendarDate {
      for date in sequence {
        self.add(date)
      }
    }
    
    /// Initialize calendar dates dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "calendar_dates.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        var serviceIDs = StringPool()
        (headerFields, dates) = try CSVByteReader.readTable(
            content, keys: [.serviceID, .date, .exceptionType], expected: [], log: &log,
            makeRow: { CalendarDate() },
            assign: { try $0.assign($2, to: $1, $3, &serviceIDs, &$4) }
        )
    }

    /// Initializes from a GTFS file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension CalendarDates: Sequence {

    public typealias Iterator = IndexingIterator<[CalendarDate]>

  public func makeIterator() -> Iterator {
    return dates.makeIterator()
  }

}

extension CalendarDates {
    public init(_ calendarDates: [CalendarDate]) {
        self.dates = calendarDates
    }
}
