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

/// Represents a service exception for a given date.
public struct CalendarDate: Hashable, Identifiable, Sendable {
    public var id: UUID
    public var serviceID: LSID
    public var date: Date
    public var exceptionType: Int
    public var nonstandard: String? = nil
    
    public init(serviceID: String, date: Date, exceptionType: Int) {
        self.id = UUID()
        self.serviceID = serviceID
        self.date = date
        self.exceptionType = exceptionType
    }
    
    fileprivate init(id: UUID) {
        self.id = id
        serviceID = ""
        date = .distantPast
        exceptionType = 0
    }

    /// Initializes from a GTFS file record.
    public init(from record: String, using headerFields: [CalendarDatesField]) throws {
        self.init(id: UUID())
        date = Date()
        var log = FeedIssueLog(file: "calendar_dates.txt", mode: .strict)
        var pools = Pools()
        try CSVByteReader.readRecord(record, count: headerFields.count) { index, field, values in
            try assign(field, to: headerFields[index], values, &pools, &log)
        }
    }

    /// Values that many rows have in common.
    fileprivate struct Pools {
        var serviceIDs = StringPool(), dates = DatePool()
    }

    /// Stores the value of one field.
    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: CalendarDatesField, _ values: CSVByteReader,
        _ pools: inout Pools, _ log: inout FeedIssueLog
    ) throws {
        switch column {
        case .serviceID: serviceID = pools.serviceIDs.string(field, in: values)
        case .date:
            if let date = pools.dates.date(field, in: values) {
                self.date = date
            } else if !log.skipsRow {
                try log.reject(.skippedRow, column: column.rawValue, value: values.string(field), error: LSError.invalidFieldType)
            }
        case .exceptionType:
            if let type = values.integer(field) {
                exceptionType = type
            } else {
                log.record(.invalidValue, column: column.rawValue, value: values.string(field))
            }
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
        var identifiers = RowIdentifiers()
        var pools = CalendarDate.Pools()
        (headerFields, dates) = try CSVByteReader.readTable(
            content, keys: [.serviceID, .date], expected: [.exceptionType], log: &log,
            makeRow: { CalendarDate(id: identifiers.next()) },
            assign: { try $0.assign($2, to: $1, $3, &pools, &$4) }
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
