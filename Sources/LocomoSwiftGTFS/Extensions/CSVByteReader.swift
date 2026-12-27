//
//  CSVByteReader.swift
//  LocomoSwift
//

import Foundation

/// Reads GTFS records straight from UTF-8 bytes, creating a `String` only when
/// a caller asks for one.
///
/// Used for the files that grow to hundreds of thousands of rows. It follows
/// the same rules as `String.splitRecords()` and `String.readRecord()`.
struct CSVByteReader {

    /// The location of one field, without its surrounding quotes.
    struct Field {
        var range: Range<Int>
        /// Whether the field contains doubled quotes that stand for one quote.
        var hasEscapedQuotes = false
    }

    private static let quote = UInt8(ascii: "\"")
    private static let comma = UInt8(ascii: ",")
    private static let lineFeed = UInt8(ascii: "\n")
    private static let carriageReturn = UInt8(ascii: "\r")

    private let bytes: UnsafeBufferPointer<UInt8>
    private var position: Int

    /// - Parameter bytes: Must stay valid for as long as the reader is used.
    init(_ bytes: UnsafeBufferPointer<UInt8>) {
        self.bytes = bytes
        position = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0 // UTF-8 byte order mark
    }

    // MARK: Records

    /// Moves to the next record, skipping blank lines. Returns `false` at the
    /// end of the file.
    mutating func advanceToNextRecord() -> Bool {
        while position < bytes.count, isLineBreak(bytes[position]) { position += 1 }
        return position < bytes.count
    }

    /// Reads the header, or returns `nil` if the file is empty.
    mutating func readHeader<FieldType: RawRepresentable>() throws -> [FieldType]?
    where FieldType.RawValue == String {
        guard advanceToNextRecord() else { return nil }
        let start = position
        var isLast = false
        while !isLast { (_, isLast) = try nextField() }
        return try String(decoding: bytes[start..<position], as: UTF8.self).readHeader()
    }

    /// Reads one record, which must have exactly `count` fields.
    mutating func readRecord(count: Int, _ body: (Int, Field) throws -> Void) throws {
        for column in 0..<count {
            let (field, isLast) = try nextField()
            guard isLast == (column == count - 1) else { throw LSError.headerRecordMismatch }
            try body(column, field)
        }
    }

    /// An upper bound of the records left to read, to size collections.
    var estimatedRecordCount: Int {
        var lineFeeds = 0, carriageReturns = 0
        for byte in bytes {
            lineFeeds += byte == Self.lineFeed ? 1 : 0
            carriageReturns += byte == Self.carriageReturn ? 1 : 0
        }
        return max(lineFeeds, carriageReturns) + 1
    }

    private mutating func nextField() throws -> (field: Field, isLast: Bool) {
        var field: Field
        if position < bytes.count, bytes[position] == Self.quote {
            field = try quotedField()
        } else {
            let start = position
            while position < bytes.count, bytes[position] != Self.comma, !isLineBreak(bytes[position]) {
                position += 1
            }
            field = Field(range: start..<position)
        }
        guard position < bytes.count, !isLineBreak(bytes[position]) else { return (field, true) }
        guard bytes[position] == Self.comma else { throw LSError.commaExpected }
        position += 1
        return (field, false)
    }

    private mutating func quotedField() throws -> Field {
        position += 1
        var field = Field(range: position..<position)
        while position < bytes.count {
            if bytes[position] == Self.quote {
                guard position + 1 < bytes.count, bytes[position + 1] == Self.quote else {
                    field.range = field.range.lowerBound..<position
                    position += 1
                    return field
                }
                field.hasEscapedQuotes = true
                position += 1
            }
            position += 1
        }
        throw LSError.quoteExpected
    }

    private func isLineBreak(_ byte: UInt8) -> Bool {
        byte == Self.lineFeed || byte == Self.carriageReturn
    }

    // MARK: Values

    func string(_ field: Field) -> String {
        let string = String(decoding: UnsafeBufferPointer(rebasing: bytes[field.range]), as: UTF8.self)
        return field.hasEscapedQuotes ? string.replacingOccurrences(of: "\"\"", with: "\"") : string
    }

    func optionalString(_ field: Field) -> String? {
        field.range.isEmpty ? nil : string(field)
    }

    func isBlank(_ field: Field) -> Bool {
        field.range.allSatisfy { bytes[$0] == UInt8(ascii: " ") || bytes[$0] == UInt8(ascii: "\t") }
    }

    func double(_ field: Field) -> Double? {
        guard !field.range.isEmpty else { return nil }
        let string = string(field)
        return Double(string) ?? Double(string.trimmingCharacters(in: .whitespaces))
    }

    func integer(_ field: Field) -> Int? {
        // 18 digits always fit in an `Int`.
        guard (1...18).contains(field.range.count) else { return slowInteger(field) }
        var value = 0
        for index in field.range {
            let digit = bytes[index] &- UInt8(ascii: "0")
            guard digit < 10 else { return slowInteger(field) }
            value = value * 10 + Int(digit)
        }
        return value
    }

    private func slowInteger(_ field: Field) -> Int? {
        Int(string(field).trimmingCharacters(in: .whitespaces))
    }

    func secondsSinceMidnight(_ field: Field) -> Int? {
        GTFSDateParsing.secondsSinceMidnight(UnsafeBufferPointer(rebasing: bytes[field.range]))
    }

    func areEqual(_ lhs: Field, _ rhs: Field) -> Bool {
        lhs.hasEscapedQuotes == rhs.hasEscapedQuotes
            && lhs.range.count == rhs.range.count
            && zip(lhs.range, rhs.range).allSatisfy { bytes[$0] == bytes[$1] }
    }
}

/// Makes unique row identifiers without asking the system for randomness on
/// every row: one random `UUID` per file, with the row number in its last bytes.
struct RowIdentifiers {
    private let base = UUID().uuid
    private var row: UInt32 = 0

    mutating func next() -> UUID {
        var uuid = base
        uuid.12 = UInt8(truncatingIfNeeded: row >> 24)
        uuid.13 = UInt8(truncatingIfNeeded: row >> 16)
        uuid.14 = UInt8(truncatingIfNeeded: row >> 8)
        uuid.15 = UInt8(truncatingIfNeeded: row)
        row &+= 1
        return UUID(uuid: uuid)
    }
}
