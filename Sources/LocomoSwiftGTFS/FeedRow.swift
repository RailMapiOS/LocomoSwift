//
//  FeedRow.swift
//  LocomoSwift
//

import Foundation

/// A row of one of the optional files of a feed, such as ``Transfer``.
///
/// ``Feed`` reads these files along with the others. To read one by itself, use
/// ``rows(from:)``:
///
/// ```swift
/// let transfers = try Transfer.rows(from: "from_stop_id,to_stop_id,transfer_type\nA,B,0")
/// ```
///
/// Only the types of LocomoSwift can conform to this protocol.
public protocol FeedRow: Hashable, Sendable {
    /// The name of the file, such as `transfers.txt`.
    static var fileName: String { get }
    /// The columns that are read.
    static var columns: [FeedColumn<Self>] { get }
    init()
}

extension FeedRow {
    /// Reads the rows of a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public static func rows(from content: String) throws -> [Self] {
        var log = FeedIssueLog(file: fileName, mode: .strict)
        return try rows(from: content, log: &log)
    }

    static func rows(from content: String, log: inout FeedIssueLog) throws -> [Self] {
        let known = Dictionary(uniqueKeysWithValues: columns.map { ($0.name, $0) })
        // The columns of the file, in its order. The table reader only sees their names.
        var assigned: [ColumnName: FeedColumn<Self>] = [:]
        for (name, column) in known { assigned[ColumnName(rawValue: name)] = column }
        return try CSVByteReader.readTable(
            content,
            keys: columns.filter { $0.role == .key }.map { ColumnName(rawValue: $0.name) },
            expected: columns.filter { $0.role == .required }.map { ColumnName(rawValue: $0.name) },
            log: &log,
            makeRow: { Self() },
            assign: { row, name, field, values, log in
                try assigned[name]?.assign(&row, field, values, &log)
            }
        ).rows
    }
}

/// The name of any column, known or not.
struct ColumnName: RawRepresentable, Hashable, Sendable {
    let rawValue: String
}

// MARK: - FeedColumn

/// How a column of a file is read into a ``FeedRow``.
public struct FeedColumn<Row>: Sendable {
    enum Role {
        /// A row is worthless without a valid value.
        case key
        /// The absence of the column is worth reporting.
        case required
        case optional
    }

    let name: String
    let role: Role
    let assign: @Sendable (inout Row, CSVByteReader.Field, CSVByteReader, inout FeedIssueLog) throws -> Void

    /// A column with a default value.
    ///
    /// - Parameter isValid: What a value must satisfy, besides having the right type.
    init<Value: FeedValue>(
        _ name: String, _ path: any WritableKeyPath<Row, Value> & Sendable, _ role: Role = .optional,
        where isValid: @escaping @Sendable (Value) -> Bool = { _ in true }
    ) {
        self.name = name
        self.role = role
        assign = { row, field, values, log in
            let value = try Self.value(field, name, role, values, &log, where: isValid)
            if let value { row[keyPath: path] = value }
        }
    }

    init<Value: FeedValue>(
        _ name: String, _ path: any WritableKeyPath<Row, Value?> & Sendable, _ role: Role = .optional
    ) {
        self.name = name
        self.role = role
        assign = { row, field, values, log in
            row[keyPath: path] = try Self.value(field, name, role, values, &log)
        }
    }

    private static func value<Value: FeedValue>(
        _ field: CSVByteReader.Field, _ name: String, _ role: Role, _ values: CSVByteReader, _ log: inout FeedIssueLog,
        where isValid: (Value) -> Bool = { _ in true }
    ) throws -> Value? {
        if field.range.isEmpty || values.isBlank(field) { return nil } // The table reader checks keys.
        if let value = Value(field, values), isValid(value) { return value }
        if role == .key {
            if !log.skipsRow { try log.reject(.skippedRow, column: name, value: values.string(field)) }
        } else if Value.isCode {
            log.record(.invalidValue, column: name, value: values.string(field))
        } else {
            try log.reject(.invalidValue, column: name, value: values.string(field))
        }
        return nil
    }
}

// MARK: - FeedValue

/// A value that can be read from a field that is not blank.
protocol FeedValue: SendableMetatype {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader)
    /// Whether this is a numeric code. GTFS adds new ones over time, so an
    /// unknown code is tolerated in strict mode.
    static var isCode: Bool { get }
}

extension FeedValue {
    static var isCode: Bool { false }
}

extension FeedValue where Self: RawRepresentable, RawValue: FixedWidthInteger {
    static var isCode: Bool { true }

    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        guard let code = values.integer(field).flatMap(RawValue.init(exactly:)) else { return nil }
        self.init(rawValue: code)
    }
}

extension String: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) { self = values.string(field) }
}

extension Int: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        guard let value = values.integer(field) else { return nil }
        self = value
    }
}

extension Double: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        guard let value = values.double(field), value.isFinite else { return nil }
        self = value
    }
}

extension Decimal: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        let text = values.trimmed(field)
        // `Decimal(string:)` stops at the first character it does not know.
        guard Double(text)?.isFinite == true else { return nil }
        self.init(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension Bool: FeedValue {
    static var isCode: Bool { true }

    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        switch values.integer(field) {
        case 0: self = false
        case 1: self = true
        default: return nil
        }
    }
}

extension URL: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) { self.init(string: values.trimmed(field)) }
}

extension ServiceTime: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        guard let time = values.time(field) else { return nil }
        self = time
    }
}

extension ServiceDate: FeedValue {
    init?(_ field: CSVByteReader.Field, _ values: CSVByteReader) {
        guard let day = values.day(field) else { return nil }
        self = day
    }
}
