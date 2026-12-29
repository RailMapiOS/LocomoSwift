//
//  Frequency.swift
//  LocomoSwift
//

import Foundation

/// A trip that runs again and again during a period, from `frequencies.txt`.
///
/// The stop times of such a trip are only a model: they give the time between
/// two stops, not the time of a run. `FeedIndex.applying(_:)`, in
/// `LocomoSwiftRT`, gives the departures of every run.
public struct Frequency: FeedRow {
    public var tripID: LSID = ""
    /// When the first vehicle leaves the first stop.
    public var startTime = ServiceTime(seconds: 0)
    /// When the period ends, at the first stop. No vehicle leaves at that time.
    public var endTime = ServiceTime(seconds: 0)
    /// The time between two departures, in seconds.
    public var headway = 0
    /// Whether vehicles leave at the exact times of ``startTimes``. Otherwise,
    /// only the time between two of them is known.
    public var isExact = false

    public init() {}

    public init(tripID: LSID, startTime: ServiceTime, endTime: ServiceTime, headway: Int, isExact: Bool = false) {
        self.tripID = tripID
        self.startTime = startTime
        self.endTime = endTime
        self.headway = headway
        self.isExact = isExact
    }

    /// When each run leaves the first stop. These times are approximate unless
    /// ``isExact`` is `true`.
    public var startTimes: [ServiceTime] {
        guard headway > 0 else { return [] }
        return stride(from: startTime.seconds, to: endTime.seconds, by: headway).map(ServiceTime.init(seconds:))
    }

    public static let fileName = "frequencies.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("trip_id", \.tripID, .key),
        .init("start_time", \.startTime, .key),
        .init("end_time", \.endTime, .key),
        .init("headway_secs", \.headway, .key, where: { $0 > 0 }),
        .init("exact_times", \.isExact),
    ]
}
