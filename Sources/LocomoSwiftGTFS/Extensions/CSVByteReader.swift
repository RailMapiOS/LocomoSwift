//
//  CSVByteReader.swift
//  LocomoSwift
//

import Foundation

/// Reads GTFS records straight from UTF-8 bytes, creating a `String` only when
/// a caller asks for one.
///
/// It follows the same rules as `String.readRecord()`, and also accepts line
/// breaks inside quoted fields and a leading byte order mark.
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
    private(set) var position: Int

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

    /// Reads the fields of one record and returns how many there were.
    @discardableResult
    mutating func readRecord(_ body: (Int, Field) throws -> Void) throws -> Int {
        var count = 0
        var isLast = false
        while !isLast {
            let field: Field
            (field, isLast) = try nextField()
            try body(count, field)
            count += 1
        }
        return count
    }

    /// Reads a single record that must have exactly `count` fields.
    static func readRecord(
        _ record: String, count: Int, _ body: (Int, Field, CSVByteReader) throws -> Void
    ) throws {
        var record = record
        try record.withUTF8 { bytes in
            let values = CSVByteReader(bytes)
            var reader = values
            let found = try reader.readRecord { column, field in
                guard column < count else { throw LSError.headerRecordMismatch }
                try body(column, field, values)
            }
            guard found == count else { throw LSError.headerRecordMismatch }
        }
    }

    /// Moves to the end of the line that contains `start`.
    private mutating func skipLine(from start: Int) {
        position = start
        while position < bytes.count, !isLineBreak(bytes[position]) { position += 1 }
    }

    private func lineNumber(at offset: Int) -> Int {
        var line = 1
        for index in 0..<offset where isLineBreak(bytes[index]) {
            let endsWithLineFeed = bytes[index] == Self.carriageReturn
                && index + 1 < bytes.count && bytes[index + 1] == Self.lineFeed
            line += endsWithLineFeed ? 0 : 1
        }
        return line
    }

    /// About how many records the file has, judging by its beginning, to size
    /// collections.
    var estimatedRecordCount: Int {
        let sample = bytes.prefix(1 << 16)
        guard !sample.isEmpty else { return 0 }
        var lineFeeds = 0, carriageReturns = 0
        for byte in sample {
            lineFeeds += byte == Self.lineFeed ? 1 : 0
            carriageReturns += byte == Self.carriageReturn ? 1 : 0
        }
        let count = max(lineFeeds, carriageReturns) + 1
        guard sample.count < bytes.count else { return count }
        // Leave some room: growing an array copies it.
        return Int(Double(count) * Double(bytes.count) / Double(sample.count) * 1.1)
    }

    private mutating func nextField() throws -> (field: Field, isLast: Bool) {
        var field: Field
        if position < bytes.count, bytes[position] == Self.quote {
            field = try quotedField()
        } else {
            let start = position
            position = endOfUnquotedField(from: start)
            field = Field(range: start..<position)
        }
        guard position < bytes.count, !isLineBreak(bytes[position]) else { return (field, true) }
        guard bytes[position] == Self.comma else { throw LSError.commaExpected }
        position += 1
        return (field, false)
    }

    /// Finds the next comma or line break, eight bytes at a time.
    private func endOfUnquotedField(from start: Int) -> Int {
        var index = start
        let raw = UnsafeRawBufferPointer(bytes)
        while index + 8 <= bytes.count {
            let word = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: index, as: UInt64.self))
            let found = Self.zeroBytes(word ^ Self.commas)
                | Self.zeroBytes(word ^ Self.lineFeeds)
                | Self.zeroBytes(word ^ Self.carriageReturns)
            if found != 0 { return index + found.trailingZeroBitCount / 8 }
            index += 8
        }
        while index < bytes.count, bytes[index] != Self.comma, !isLineBreak(bytes[index]) { index += 1 }
        return index
    }

    private static let ones: UInt64 = 0x0101_0101_0101_0101
    private static let commas = ones &* UInt64(comma)
    private static let lineFeeds = ones &* UInt64(lineFeed)
    private static let carriageReturns = ones &* UInt64(carriageReturn)

    /// Sets the high bit of the bytes that are zero. Bits above the first zero
    /// byte may be wrong, so only the lowest one counts.
    private static func zeroBytes(_ word: UInt64) -> UInt64 {
        (word &- ones) & ~word & 0x8080_8080_8080_8080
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

    func trimmed(_ field: Field) -> String {
        string(field).trimmingCharacters(in: .whitespaces)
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

    func time(_ field: Field) -> ServiceTime? {
        ServiceTime(utf8: UnsafeBufferPointer(rebasing: bytes[field.range]))
    }

    func day(_ field: Field) -> ServiceDate? {
        guard field.range.count == 8, let number = integer(field) else { return ServiceDate(string(field)) }
        return ServiceDate(number: number)
    }

    /// Reads a numeric code. An unknown one is reported and read as `nil`, in
    /// both modes.
    func code<Code: RawRepresentable<UInt8>>(
        _ field: Field, _ column: some RawRepresentable<String>, _ log: inout FeedIssueLog
    ) -> Code? {
        if isBlank(field) { return nil }
        if let code = integer(field).flatMap(UInt8.init(exactly:)).flatMap(Code.init(rawValue:)) { return code }
        log.record(.invalidValue, column: column.rawValue, value: string(field))
        return nil
    }

    /// Parses a field that may be blank. A value that `parse` refuses is
    /// reported and read as `nil`.
    func optional<Value>(
        _ field: Field,
        _ column: some RawRepresentable<String>,
        _ log: inout FeedIssueLog,
        _ parse: (String) -> Value?
    ) throws -> Value? {
        let text = trimmed(field)
        guard !text.isEmpty else { return nil }
        if let value = parse(text) { return value }
        try log.reject(.invalidValue, column: column.rawValue, value: text, error: LSAssignError.invalidValue)
        return nil
    }

    fileprivate func bytes(of field: Field) -> UnsafeRawBufferPointer {
        UnsafeRawBufferPointer(UnsafeBufferPointer(rebasing: bytes[field.range]))
    }
}

// MARK: - Tables

extension CSVByteReader {

    /// Reads a whole file.
    ///
    /// In strict mode, the first problem is thrown. In lenient mode, it is
    /// logged, and a row is skipped only when it cannot be trusted: broken
    /// quotes, shifted fields, or no identifier.
    ///
    /// - Parameters:
    ///   - keys: The columns a row is worthless without.
    ///   - expected: Other columns whose absence is worth reporting.
    ///   - assign: Stores one field into its row.
    ///   - finish: Called for each row that is kept, before it is added.
    static func readTable<Column: RawRepresentable & Equatable, Row>(
        _ content: String,
        keys: [Column],
        expected: [Column],
        log: inout FeedIssueLog,
        makeRow: () -> Row,
        assign: (inout Row, Column, Field, CSVByteReader, inout FeedIssueLog) throws -> Void,
        finish: (inout Row) -> Void = { _ in }
    ) throws -> (columns: [Column], rows: [Row]) where Column.RawValue == String {
        var content = content
        return try content.withUTF8 { bytes in
            let values = CSVByteReader(bytes)
            var reader = values
            var rows: [Row] = []

            let columns: [Column]
            do {
                guard let header: [Column] = try reader.readHeader() else { return ([], []) }
                columns = header
            } catch {
                try log.reject(.unreadableFile, error: error)
                return ([], [])
            }
            for column in keys where !columns.contains(column) {
                try log.reject(.missingColumn, column: column.rawValue, error: LSError.missingRequiredFields)
            }
            for column in expected where !columns.contains(column) {
                log.record(.missingColumn, column: column.rawValue)
            }
            guard keys.allSatisfy(columns.contains) else { return (columns, []) }
            // Fields after the last important one may be left out.
            let minimumCount = (columns.lastIndex { keys.contains($0) || expected.contains($0) } ?? 0) + 1
            let isKey = columns.map(keys.contains)

            rows.reserveCapacity(reader.estimatedRecordCount)
            while reader.advanceToNextRecord() {
                let start = reader.position
                log.beginRow()
                var row = makeRow()
                var hasExtraValue = false
                do {
                    let count = try reader.readRecord { index, field in
                        guard index < columns.count else {
                            hasExtraValue = hasExtraValue || !values.isBlank(field)
                            return
                        }
                        if isKey[index], values.isBlank(field) {
                            try log.reject(.skippedRow, column: columns[index].rawValue, error: LSError.missingRequiredFields)
                        }
                        try assign(&row, columns[index], field, values, &log)
                    }
                    if count != columns.count {
                        let end = reader.position
                        reader.skipLine(from: start) // A stray quote may have swallowed other lines.
                        // An invalid value in a long row hints at an unquoted comma,
                        // which shifts the other values into the wrong columns.
                        let isUsable = reader.position == end && (count > columns.count
                            ? !hasExtraValue && !log.rowHasInvalidValue
                            : count >= minimumCount)
                        try log.reject(isUsable ? .unevenRow : .skippedRow, error: LSError.headerRecordMismatch)
                    }
                } catch {
                    try log.reject(.skippedRow, error: error)
                    reader.skipLine(from: start)
                }
                if !log.skipsRow {
                    finish(&row)
                    rows.append(consume row)
                }
                log.endRow { values.lineNumber(at: start) }
            }
            return (columns, rows)
        }
    }
}

// MARK: - Shared values

/// Gives equal fields the same `String` storage, so that an identifier repeated
/// on thousands of rows is allocated once.
struct StringPool {
    private var entries: [(range: Range<Int>, string: String)] = []
    /// An open-addressing hash table of indexes into `entries`, or -1.
    private var slots = [Int32](repeating: -1, count: 256)
    private var last: Int?

    mutating func string(_ field: CSVByteReader.Field, in reader: CSVByteReader) -> String {
        // Swift stores up to 15 bytes without allocating.
        guard field.range.count > 15, !field.hasEscapedQuotes else { return reader.string(field) }
        let bytes = reader.bytes(of: field)
        // Rows often repeat the value of the row before them.
        if let last, matches(last, bytes, in: reader) { return entries[last].string }

        var slot = Self.hash(bytes) & (slots.count - 1)
        while slots[slot] >= 0 {
            let index = Int(slots[slot])
            if matches(index, bytes, in: reader) {
                last = index
                return entries[index].string
            }
            slot = (slot + 1) & (slots.count - 1)
        }
        let string = reader.string(field)
        slots[slot] = Int32(entries.count)
        last = entries.count
        entries.append((field.range, string))
        if entries.count * 2 > slots.count { grow(reader) }
        return string
    }

    private func matches(_ index: Int, _ bytes: UnsafeRawBufferPointer, in reader: CSVByteReader) -> Bool {
        let range = entries[index].range
        guard range.count == bytes.count, let address = bytes.baseAddress,
              let other = reader.bytes(of: .init(range: range)).baseAddress
        else { return false }
        return memcmp(address, other, bytes.count) == 0
    }

    private mutating func grow(_ reader: CSVByteReader) {
        slots = [Int32](repeating: -1, count: slots.count * 4)
        for (index, entry) in entries.enumerated() {
            var slot = Self.hash(reader.bytes(of: .init(range: entry.range))) & (slots.count - 1)
            while slots[slot] >= 0 { slot = (slot + 1) & (slots.count - 1) }
            slots[slot] = Int32(index)
        }
    }

    private static func hash(_ bytes: UnsafeRawBufferPointer) -> Int {
        var hash: UInt64 = 0x9E37_79B9_7F4A_7C15
        func mix(_ word: UInt64) {
            hash = (hash ^ word) &* 0xFF51_AFD7_ED55_8CCD
            hash ^= hash >> 32
        }
        var offset = 0
        while offset + 8 <= bytes.count {
            mix(bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
            offset += 8
        }
        while offset < bytes.count {
            mix(UInt64(bytes[offset]))
            offset += 1
        }
        return Int(truncatingIfNeeded: hash)
    }
}

/// Reads the sequence numbers that order the stops of a trip, or the points of
/// a shape. In lenient mode, a missing one follows the row before it.
struct SequenceReader {
    let isLenient: Bool
    private var value: UInt?
    private var last: (group: String, value: UInt)?

    init(isLenient: Bool) { self.isLenient = isLenient }

    mutating func read(
        _ field: CSVByteReader.Field, _ column: some RawRepresentable<String>,
        _ values: CSVByteReader, _ log: inout FeedIssueLog
    ) throws {
        value = values.integer(field).flatMap(UInt32.init(exactly:)).map(UInt.init)
        if value == nil {
            try log.reject(.invalidValue, column: column.rawValue, value: values.string(field), error: LSAssignError.invalidValue)
        }
    }

    /// The number for the row just read, which belongs to `group`.
    mutating func next(for group: String) -> UInt {
        defer { value = nil }
        guard isLenient else { return value ?? 0 }
        let number = value ?? (last?.group == group ? last!.value &+ 1 : 0)
        last = (group, number)
        return number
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
