//
//  Notice.swift
//  LocomoSwift
//

import Foundation

/// A text to show to passengers, from `notices.txt`.
///
/// A ``NoticeAssignment`` tells what it is about.
public struct Notice: FeedRow, Identifiable {
    /// The ``noticeID``.
    public var id: LSID { noticeID }
    public var noticeID: LSID = ""
    public var text: String = ""

    public init() {}

    public static let fileName = "notices.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("notice_id", \.noticeID, .key),
        .init("display_text", \.text, .required),
    ]
}

/// The route, trip, or part of a trip that a ``Notice`` is about, from
/// `notice_assignments.txt`.
public struct NoticeAssignment: FeedRow {
    public var noticeID: LSID = ""
    /// The file of the record: `routes`, `trips`, or `trip_segments`.
    public var tableName: String = ""
    /// The identifier of the route, trip, or ``TripSegment``.
    public var recordID: LSID = ""

    public init() {}

    public static let fileName = "notice_assignments.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("notice_id", \.noticeID, .key),
        .init("table_name", \.tableName, .key),
        .init("record_id", \.recordID, .key),
    ]
}

/// A part of a trip, from `trip_segments.txt`.
public struct TripSegment: FeedRow, Identifiable {
    /// The ``segmentID``.
    public var id: LSID { segmentID }
    public var segmentID: LSID = ""
    public var tripID: LSID = ""
    /// The ``StopTime/stopSequenceNumber`` of the first stop.
    public var fromStopSequence = 0
    /// The ``StopTime/stopSequenceNumber`` of the last stop, which is included.
    public var toStopSequence = 0

    public init() {}

    public static let fileName = "trip_segments.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("trip_segment_id", \.segmentID, .key),
        .init("trip_id", \.tripID, .key),
        .init("from_stop_sequence", \.fromStopSequence, .key),
        .init("to_stop_sequence", \.toStopSequence, .key),
    ]
}
