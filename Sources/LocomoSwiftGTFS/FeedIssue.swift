//
//  FeedIssue.swift
//  LocomoSwift
//

import Foundation

/// A problem found while loading a feed.
///
/// Published feeds are often incomplete. Rather than rejecting a whole feed for
/// one bad row, loading keeps everything it can read and lists the rest in
/// ``Feed/issues``. Similar problems are grouped: ``count`` tells how many times
/// one occurred, while ``line`` and ``value`` describe the first occurrence.
///
/// In strict mode, nothing is worked around: the first issue is thrown.
///
/// ```swift
/// do {
///     let feed = try await Feed(contentsOfURL: url, mode: .strict)
/// } catch let issue as FeedIssue {
///     print(issue.file, issue.line ?? 0, issue.column ?? "")
/// }
/// ```
public struct FeedIssue: Hashable, Sendable {

    /// What went wrong, and what was done about it.
    public enum Kind: String, Hashable, Sendable {
        /// A file required by GTFS is missing or empty.
        case missingFile
        /// A file is present but could not be read. It was ignored.
        case unreadableFile
        /// A file is not one of those that LocomoSwift reads. It was ignored.
        ///
        /// GTFS lets producers add files of their own, so this is not a mistake
        /// of the feed. It is listed in strict mode too.
        case unsupportedFile
        /// A file is not valid UTF-8. Its text was converted, so accented
        /// characters may be wrong.
        case invalidEncoding
        /// A required column is missing. Without the column that identifies its
        /// rows, the whole file was ignored.
        case missingColumn
        /// A row is malformed or has no identifier, or a point is far away from
        /// the rest of its shape. It was ignored.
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
    /// Why a file or a row could not be read, if ``kind`` does not say it all.
    public let reason: String?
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

extension FeedIssue: LocalizedError {
    public var errorDescription: String? {
        reason.map { "\(description): \($0)" } ?? description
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

    /// Throws the issue in strict mode, or records it and goes on.
    mutating func reject(
        _ kind: FeedIssue.Kind, column: String? = nil, value: String? = nil, reason: (any Error)? = nil
    ) throws {
        guard isLenient else { throw issue(kind, column, value, reason) }
        if kind == .skippedRow { skipsRow = true }
        record(kind, column: column, value: value, reason: reason)
    }

    /// Records an issue that is tolerated in both modes.
    mutating func record(
        _ kind: FeedIssue.Kind, column: String? = nil, value: String? = nil, reason: (any Error)? = nil
    ) {
        if kind == .invalidValue { rowHasInvalidValue = true }
        if let index = issues.firstIndex(where: { $0.kind == kind && $0.column == column }) {
            issues[index].count += 1
        } else {
            issues.append(issue(kind, column, value, reason))
            unlocated = (unlocated?.lowerBound ?? issues.count - 1)..<issues.count
        }
    }

    private func issue(
        _ kind: FeedIssue.Kind, _ column: String?, _ value: String?, _ reason: (any Error)?
    ) -> FeedIssue {
        FeedIssue(
            kind: kind, file: file, column: column, line: nil,
            value: value.map { String($0.prefix(80)) }, reason: reason?.localizedDescription
        )
    }

    mutating func beginRow() {
        skipsRow = false
        rowHasInvalidValue = false
        unlocated = nil
    }

    /// Finding a line number means counting line breaks, so `line` is only
    /// called when the row is the first to have a problem.
    mutating func endRow(line: () -> Int?) {
        guard let unlocated else { return }
        let number = line()
        for index in unlocated { issues[index].line = number }
    }
}
