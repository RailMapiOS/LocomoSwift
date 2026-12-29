//
//  LiveStopTime.swift
//  LocomoSwift
//

import Foundation
import LocomoSwiftGTFS

/// The passage of a trip at a stop on a given day, with its realtime prediction.
///
/// See ``LiveFeedIndex``.
public struct LiveStopTime: Hashable, Identifiable, Sendable {

    public enum Status: Hashable, Sendable {
        /// The trip stops here.
        case scheduled
        /// The trip stops here, and is not part of the schedule.
        case added
        /// The trip runs, but does not stop here.
        case skipped
        /// The trip does not run. In a list of departures, it may also run but
        /// end at this stop.
        case canceled
    }

    /// A trip, its day, and the position of a stop in it.
    public struct ID: Hashable, Sendable {
        public let tripID: LSID
        public let day: ServiceDate
        /// When this run of the trip leaves its first stop, or `nil` for a trip
        /// that runs once a day. See ``LiveStopTime/frequency``.
        public let startTime: ServiceTime?
        public let stopSequenceNumber: UInt
    }

    public let id: ID
    /// The stop where the trip stops, which may be another platform than the one
    /// in ``stopTime``.
    public internal(set) var stopID: LSID
    public internal(set) var status: Status
    /// The trip as scheduled, or `nil` if it was added.
    public let trip: Trip?
    /// The stop time as scheduled, or `nil` if the trip was added or replaced.
    ///
    /// Its times are only a model if there is a ``frequency``.
    public let stopTime: StopTime?
    /// How often the trip runs, or `nil` if it runs once a day.
    ///
    /// Unless it is `isExact`, the scheduled times are approximate:
    /// rather than showing them, tell passengers how long they may wait.
    public let frequency: Frequency?

    public let scheduledArrival: Date?
    public let scheduledDeparture: Date?
    /// The predicted arrival, or `nil` if there is no prediction.
    public internal(set) var estimatedArrival: Date?
    /// The predicted departure, or `nil` if there is no prediction.
    public internal(set) var estimatedDeparture: Date?

    /// The realtime update of the trip, if there is one.
    public let update: RealtimeTripUpdate?

    public var tripID: LSID { id.tripID }
    /// The service day of the trip. The trip may stop here on the day after.
    public var day: ServiceDate { id.day }

    /// The predicted arrival or, failing that, the scheduled one.
    public var arrival: Date? { estimatedArrival ?? scheduledArrival }
    /// The predicted departure or, failing that, the scheduled one.
    public var departure: Date? { estimatedDeparture ?? scheduledDeparture }

    /// How late the arrival is, in seconds. Negative if it is early, and `nil`
    /// if there is no prediction.
    public var arrivalDelay: TimeInterval? { Self.delay(estimatedArrival, scheduledArrival) }
    /// How late the departure is, in seconds. Negative if it is early, and `nil`
    /// if there is no prediction.
    public var departureDelay: TimeInterval? { Self.delay(estimatedDeparture, scheduledDeparture) }

    private static func delay(_ estimated: Date?, _ scheduled: Date?) -> TimeInterval? {
        guard let estimated, let scheduled else { return nil }
        return estimated.timeIntervalSince(scheduled)
    }
}

/// One run of a trip.
struct TripRun: Hashable {
    let tripID: LSID
    let day: ServiceDate
    /// When the run leaves the first stop, for a trip that runs at a frequency.
    var startTime: ServiceTime?
    var frequency: Frequency?

    // The frequency follows from the rest.
    static func == (left: TripRun, right: TripRun) -> Bool {
        left.tripID == right.tripID && left.day == right.day && left.startTime == right.startTime
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(tripID)
        hasher.combine(day)
        hasher.combine(startTime)
    }

    /// The moment to count the times of `rows` from.
    func start(_ rows: [StopTime], in timeZone: TimeZone) -> Date {
        let start = day.start(in: timeZone)
        guard let startTime, let first = rows.first?.departure ?? rows.first?.arrival else { return start }
        return start.addingTimeInterval(TimeInterval(startTime.seconds - first.seconds))
    }
}

extension LiveStopTime {
    /// The passage as scheduled, for a service day that starts at `start`.
    init(_ row: StopTime, of trip: Trip?, _ run: TripRun, startingAt start: Date, _ update: RealtimeTripUpdate? = nil) {
        func date(_ time: ServiceTime?) -> Date? {
            time.map { start.addingTimeInterval(TimeInterval($0.seconds)) }
        }
        self.init(
            id: ID(tripID: row.tripID, day: run.day, startTime: run.startTime, stopSequenceNumber: row.stopSequenceNumber),
            stopID: row.stopID, status: .scheduled, trip: trip, stopTime: row, frequency: run.frequency,
            scheduledArrival: date(row.arrival ?? row.departure), scheduledDeparture: date(row.departure ?? row.arrival),
            estimatedArrival: nil, estimatedDeparture: nil, update: update
        )
    }
}
