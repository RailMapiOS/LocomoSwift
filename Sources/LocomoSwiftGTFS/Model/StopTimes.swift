//
//  StopTimes.swift
//  RailMapAPI
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation

// MARK: StopTimeField

/// Describes the various fields found within a ``Route`` record or header.
///
/// `StopTimeField`s are generally members of `Set`s that enumerate
/// the fields found within a ``StopTime`` record or header. The following,
/// for example, returns the `Set` of route fields found within
/// the `myStopTimes` feed header:
/// ```swift
///   let fields = myStopTimes.headerFields
/// ```
///
/// Should you need it, use `rawValue` to obtain the GTFS stop time field name
/// associated with an `StopTimeField` value as a `String`:
/// ```swift
///   let gtfsField = StopTimeField.details.rawValue  //  Returns "route_desc"
/// ```
public enum StopTimeField: String, Hashable, Sendable {
    /// Trip ID field.
    case tripID = "trip_id"
    /// Trip arrival field.
    case arrival = "arrival_time"
    /// Trip departure field.
    case departure = "departure_time"
    /// Stop ID field.
    case stopID = "stop_id"
    /// Stop sequence number field.
    case stopSequenceNumber = "stop_sequence"
    /// Stop heading sign field.
    case stopHeadingSign = "stop_headsign"
    /// Stop pickup type field.
    case pickupType = "pickup_type"
    /// Stop drop off type field.
    case dropOffType = "drop_off_type"
    /// Stop continuous pickup field.
    case continuousPickup = "continuous_pickup"
    /// Stop continuous drop off field.
    case continuousDropOff = "continuous_drop_off"
    /// Stop distance traveled for shape field.
    case distanceTraveledForShape = "shape_dist_traveled"
    /// Stop time point type field.
    case timePointType = "timepoint"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

// MARK: - Boarding

/// How passengers board or leave at a stop.
public enum BoardingType: UInt8, Hashable, Codable, Sendable {
    /// As scheduled.
    case regular = 0
    /// Not possible.
    case notAvailable = 1
    /// By phoning the agency.
    case phoneAgency = 2
    /// By arranging it with the driver.
    case askDriver = 3
}

/// Whether passengers can board or leave anywhere along the way.
public enum ContinuousBoarding: UInt8, Hashable, Codable, Sendable {
    /// Anywhere.
    case continuous = 0
    /// Only at stops.
    case notAvailable = 1
    /// By phoning the agency.
    case phoneAgency = 2
    /// By arranging it with the driver.
    case askDriver = 3
}

/// Whether the times at a stop are respected.
public enum TimePointType: UInt8, Hashable, Codable, Sendable {
    case approximate = 0
    case exact = 1
}

// MARK: - StopTime

/// The passage of a trip at a stop.
public struct StopTime: Hashable, Identifiable, Sendable {
    // Fields are sorted by size, to leave no gap between them: large feeds have
    // millions of stop times.
    public var tripID: LSID = ""
    public var stopID: LSID = ""
    public var stopHeadingSign: String?
    public var distanceTraveledForShape: Double?
    private var sequence: UInt32 = 0
    /// Arrival time, counted from the start of the service day of the trip.
    public var arrival: ServiceTime?
    /// Departure time, counted from the start of the service day of the trip.
    public var departure: ServiceTime?
    public var pickupType: BoardingType?
    public var dropOffType: BoardingType?
    public var continuousPickup: ContinuousBoarding?
    public var continuousDropOff: ContinuousBoarding?
    public var timePointType: TimePointType?

    /// The position of the stop in the trip. Numbers increase along the trip,
    /// but may skip values.
    public var stopSequenceNumber: UInt {
        get { UInt(sequence) }
        set { sequence = UInt32(clamping: newValue) }
    }

    /// A trip, and the position of a stop in it.
    public struct ID: Hashable, Sendable {
        public let tripID: LSID
        public let stopSequenceNumber: UInt

        public init(tripID: LSID, stopSequenceNumber: UInt) {
            self.tripID = tripID
            self.stopSequenceNumber = stopSequenceNumber
        }
    }

    public var id: ID { ID(tripID: tripID, stopSequenceNumber: stopSequenceNumber) }

    public init(
        tripID: LSID = "",
        arrival: ServiceTime? = nil,
        departure: ServiceTime? = nil,
        stopID: LSID = "",
        stopSequenceNumber: UInt = 0,
        stopHeadingSign: String? = nil,
        pickupType: BoardingType? = nil,
        dropOffType: BoardingType? = nil,
        continuousPickup: ContinuousBoarding? = nil,
        continuousDropOff: ContinuousBoarding? = nil,
        distanceTraveledForShape: Double? = nil,
        timePointType: TimePointType? = nil
    ) {
        self.tripID = tripID
        self.arrival = arrival
        self.departure = departure
        self.stopID = stopID
        self.stopHeadingSign = stopHeadingSign
        self.pickupType = pickupType
        self.dropOffType = dropOffType
        self.continuousPickup = continuousPickup
        self.continuousDropOff = continuousDropOff
        self.distanceTraveledForShape = distanceTraveledForShape
        self.timePointType = timePointType
        self.stopSequenceNumber = stopSequenceNumber
    }
}

extension StopTime: CustomStringConvertible {
    public var description: String {
        return "StopTime: \(self.tripID) \(self.stopID)"
    }
}

// MARK: - StopTimes

/// - Tag: StopTimes
public struct StopTimes: Identifiable, RandomAccessCollection, Sendable {
    public let id = UUID()
    public var headerFields = [StopTimeField]()
    public var stopTimes = [StopTime]()
    
    public var startIndex: Int { stopTimes.startIndex }
    public var endIndex: Int { stopTimes.endIndex }

    public subscript(index: Int) -> StopTime {
        get {
            return stopTimes[index]
        }
        set(newValue) {
            stopTimes[index] = newValue
        }
    }
    
    mutating func add(_ stopTime: StopTime) {
        // TODO: Add to header fields supported by this collection
        self.stopTimes.append(stopTime)
    }
    
    mutating func remove(_ stopTime: StopTime) {
    }
    
    init<S: Sequence>(_ sequence: S)
    where S.Iterator.Element == StopTime {
        for stopTime in sequence {
            self.add(stopTime)
        }
    }
    
    /// Initialize stop times dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "stop_times.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        var tripIDs = StringPool(), stopIDs = StringPool(), headSigns = StringPool()
        var sequences = SequenceReader(isLenient: log.isLenient)
        (headerFields, stopTimes) = try CSVByteReader.readTable(
            content, keys: [.tripID], expected: [.stopID, .stopSequenceNumber, .arrival, .departure], log: &log,
            makeRow: { StopTime() },
            assign: { stopTime, column, field, values, log in
                func time() -> ServiceTime? {
                    if let time = values.time(field) { return time }
                    if !values.isBlank(field) {
                        log.record(.invalidValue, column: column.rawValue, value: values.string(field))
                    }
                    return nil
                }
                switch column {
                case .tripID: stopTime.tripID = tripIDs.string(field, in: values)
                case .stopID: stopTime.stopID = stopIDs.string(field, in: values)
                case .arrival: stopTime.arrival = time()
                case .departure: stopTime.departure = time()
                case .stopSequenceNumber: try sequences.read(field, column, values, &log)
                case .stopHeadingSign:
                    stopTime.stopHeadingSign = field.range.isEmpty ? nil : headSigns.string(field, in: values)
                case .pickupType: stopTime.pickupType = values.code(field, column, &log)
                case .dropOffType: stopTime.dropOffType = values.code(field, column, &log)
                case .continuousPickup: stopTime.continuousPickup = values.code(field, column, &log)
                case .continuousDropOff: stopTime.continuousDropOff = values.code(field, column, &log)
                case .distanceTraveledForShape: stopTime.distanceTraveledForShape = values.double(field)
                case .timePointType: stopTime.timePointType = values.code(field, column, &log)
                case .nonstandard: break
                }
            },
            finish: { $0.stopSequenceNumber = sequences.next(for: $0.tripID) }
        )
    }

    /// Initialize stop times dataset from file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension StopTimes {
    public typealias Iterator = IndexingIterator<[StopTime]>
    
    public func makeIterator() -> Iterator {
        return stopTimes.makeIterator()
    }
}

extension StopTimes {
    public init(_ stopTimes: [StopTime]) {
        self.stopTimes = stopTimes
    }
}
