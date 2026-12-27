//
//  FeedIssue.swift
//  LocomoSwift
//

import Foundation

/// A problem found while loading a feed, and worked around.
///
/// Published feeds are often incomplete. Rather than rejecting a whole feed for
/// one bad row, loading keeps everything it can read and lists the rest in
/// ``Feed/issues``. Similar problems are grouped: ``count`` tells how many times
/// one occurred, while ``line`` and ``value`` describe the first occurrence.
public struct FeedIssue: Hashable, Sendable {

    /// What went wrong, and what was done about it.
    public enum Kind: String, Hashable, Sendable {
        /// A file required by GTFS is missing or empty.
        case missingFile
        /// A file is present but could not be read. It was ignored.
        case unreadableFile
        /// A file is not valid UTF-8. Its text was converted, so accented
        /// characters may be wrong.
        case invalidEncoding
        /// A required column is missing. Without the column that identifies its
        /// rows, the whole file was ignored.
        case missingColumn
        /// A row is malformed or has no identifier. It was ignored.
        case skippedRow
        /// A row has too few or too many fields, but its main fields are there.
        /// It was kept.
        case unevenRow
        /// A value could not be read. It was replaced with `nil` or a default,
        /// and the rest of its row was kept.
        case invalidValue
    }

    public let kind: Kind
    /// The name of the file, such as `stops.txt`.
    public let file: String
    /// The GTFS name of the column, such as `stop_lat`.
    public let column: String?
    /// The line of the first occurrence, starting at 1 for the header.
    public internal(set) var line: Int?
    /// The value found at the first occurrence.
    public let value: String?
    /// How many times the problem occurred.
    public internal(set) var count = 1
}

extension FeedIssue: CustomStringConvertible {
    public var description: String {
        var text = line.map { "\(file):\($0): \(kind.rawValue)" } ?? "\(file): \(kind.rawValue)"
        if let column { text += " \(column)" }
        if let value { text += " \"\(value)\"" }
        return count > 1 ? "\(text) (\(count) times)" : text
    }
}

// MARK: - FeedIssueLog

/// Collects the issues of one file, or throws the first one in strict mode.
struct FeedIssueLog {
    let file: String
    let isLenient: Bool
    private(set) var issues: [FeedIssue] = []
    /// Whether the current row must be left out.
    private(set) var skipsRow = false
    /// Whether a value of the current row could not be read.
    private(set) var rowHasInvalidValue = false
    /// Issues recorded since the last call to `endRow`.
    private var unlocated: Range<Int>?

    init(file: String, mode: Feed.LoadingMode) {
        self.file = file
        isLenient = mode == .lenient
    }

    /// Throws `error` in strict mode, or records the issue and goes on.
    mutating func reject(
        _ kind: FeedIssue.Kind, column: String? = nil, value: String? = nil, error: any Error
    ) throws {
        guard isLenient else { throw error }
        if kind == .skippedRow { skipsRow = true }
        record(kind, column: column, value: value)
    }

    /// Records an issue that is tolerated in both modes.
    mutating func record(_ kind: FeedIssue.Kind, column: String? = nil, value: String? = nil) {
        if kind == .invalidValue { rowHasInvalidValue = true }
        if let index = issues.firstIndex(where: { $0.kind == kind && $0.column == column }) {
            issues[index].count += 1
        } else {
            issues.append(FeedIssue(kind: kind, file: file, column: column, line: nil, value: value.map { String($0.prefix(80)) }))
            unlocated = (unlocated?.lowerBound ?? issues.count - 1)..<issues.count
        }
    }

    mutating func beginRow() {
        skipsRow = false
        rowHasInvalidValue = false
        unlocated = nil
    }

    /// Finding a line number means counting line breaks, so `line` is only
    /// called when the row is the first to have a problem.
    mutating func endRow(line: () -> Int) {
        guard let unlocated else { return }
        let number = line()
        for index in unlocated { issues[index].line = number }
    }
}
