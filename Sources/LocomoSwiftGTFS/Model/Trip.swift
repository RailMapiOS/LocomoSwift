//
//  Trip.swift
//  RailMapAPI
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation

// MARK: TripField

/// All fields that may appear within a `Trip` record.
public enum TripField: String, Hashable, Sendable {
    /// Route ID field.
    case routeID = "route_id"
    /// Service ID field.
    case serviceID = "service_id"
    /// Trip ID field.
    case tripID = "trip_id"
    /// Head sign field.
    case headSign = "trip_headsign"
    /// Short name field.
    case shortName = "trip_short_name"
    /// Direction ID field.
    case direction = "direction_id"
    /// Block ID field.
    case blockID = "block_id"
    /// Shape ID field.
    case shapeID = "shape_id"
    /// Is accessible field.
    case isAccessible = "wheelchair_accessible"
    /// Bikes allowed field.
    case bikesAllowed = "bikes_allowed"
    // case scheduledTripID = "schd_trip_id" // This is not in GTFS??
    // case dir = "direction" // This is not in GTFS??
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

// MARK: - Direction

/// The direction of travel of a trip.
///
/// GTFS only says that trips of a route with different values travel in
/// opposite directions. Which one is outbound is up to the agency.
///
/// - Tag: Direction
public enum Direction: UInt, Hashable, Sendable {
    case outbound = 0
    case inbound = 1
}

// MARK: - BikesAllowed

/// Whether bikes are allowed on a trip.
public enum BikesAllowed: UInt, Hashable, Sendable {
    case unknown = 0
    /// The vehicle can take at least one bike.
    case allowed = 1
    case notAllowed = 2
}

// MARK: - Trip

/// A representation of a single Trip record.
public struct Trip: Hashable, Identifiable, Sendable {
    /// The ``tripID``.
    public var id: LSID { tripID }
    public var routeID: LSID = ""
    public var serviceID: LSID = ""
    public var tripID: LSID = ""
    public var headSign: String?
    public var shortName: String?
    public var blockID: LSID?
    public var shapeID: LSID?
    public var direction: Direction?
    /// Whether the vehicle can take a passenger in a wheelchair.
    public var accessibility: Accessibility?
    public var bikesAllowed: BikesAllowed?

    @available(*, unavailable, renamed: "accessibility")
    public var isAccessible: Accessibility? { accessibility }

    public static let requiredFields: Set =
    [TripField.routeID, TripField.serviceID, TripField.tripID]
    
    public init(
        routeID: LSID = "",
        serviceID: LSID = "",
        tripID: LSID = "",
        headSign: String? = nil,
        shortName: String? = nil,
        shapeID: LSID? = nil,
        blockID: LSID? = nil,
        direction: Direction? = nil,
        accessibility: Accessibility? = nil,
        bikesAllowed: BikesAllowed? = nil
    ) {
        self.routeID = routeID
        self.serviceID = serviceID
        self.tripID = tripID
        self.headSign = headSign
        self.shortName = shortName
        self.shapeID = shapeID
        self.blockID = blockID
        self.direction = direction
        self.accessibility = accessibility
        self.bikesAllowed = bikesAllowed
    }
    
    public init(
        from record: String,
        using headers: [TripField]
    ) throws {
        self.init()
        var log = FeedIssueLog(file: "trips.txt", mode: .strict)
        var pools = StringPools()
        try CSVByteReader.readRecord(record, count: headers.count) { index, field, values in
            assign(field, to: headers[index], values, &pools, &log)
        }
    }

    /// Values that many trips have in common.
    fileprivate struct StringPools {
        var routeIDs = StringPool(), serviceIDs = StringPool(), headSigns = StringPool(), shapeIDs = StringPool()
    }

    /// Stores the value of one field.
    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: TripField, _ values: CSVByteReader,
        _ pools: inout StringPools, _ log: inout FeedIssueLog
    ) {
        switch column {
        case .routeID: routeID = pools.routeIDs.string(field, in: values)
        case .serviceID: serviceID = pools.serviceIDs.string(field, in: values)
        case .tripID: tripID = values.string(field)
        case .headSign: headSign = field.range.isEmpty ? nil : pools.headSigns.string(field, in: values)
        case .shortName: shortName = values.optionalString(field)
        case .direction: direction = values.code(field, column, &log)
        case .blockID: blockID = values.optionalString(field)
        case .shapeID: shapeID = field.range.isEmpty ? nil : pools.shapeIDs.string(field, in: values)
        case .isAccessible: accessibility = values.code(field, column, &log)
        case .bikesAllowed: bikesAllowed = values.code(field, column, &log)
        case .nonstandard: break
        }
    }
}

extension Trip: CustomStringConvertible {
    public var description: String {
        return "Trip: \(self.tripID)"
    }
}

// MARK: - Trips

/// - Tag: Trips
public struct Trips: Identifiable, RandomAccessCollection, Sendable {
    public let id = UUID()
    public var headerFields = [TripField]()
    public var trips = [Trip]()
    
    public var startIndex: Int { trips.startIndex }
    public var endIndex: Int { trips.endIndex }

    public subscript(index: Int) -> Trip {
        get {
            return trips[index]
        }
        set(newValue) {
            trips[index] = newValue
        }
    }
    
    mutating func add(_ trip: Trip) {
        // TODO: Add to header fields supported by this collection
        self.trips.append(trip)
    }
    
    mutating func remove(_ trip: Trip) {
    }
    
    init<S: Sequence>(_ sequence: S)
    where S.Iterator.Element == Trip {
        for trip in sequence {
            self.add(trip)
        }
    }
    
    /// Initialize trips dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "trips.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        var pools = Trip.StringPools()
        (headerFields, trips) = try CSVByteReader.readTable(
            content, keys: [.tripID], expected: [.routeID, .serviceID], log: &log,
            makeRow: { Trip() },
            assign: { trip, column, field, values, log in trip.assign(field, to: column, values, &pools, &log) }
        )
    }

    /// Initialize trips dataset from file.
    init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension Trips {
    public typealias Iterator = IndexingIterator<[Trip]>
    
    public func makeIterator() -> Iterator {
        return trips.makeIterator()
    }
}

extension Trips {
    public init(_ trips: [Trip]) {
        self.trips = trips
    }
}
