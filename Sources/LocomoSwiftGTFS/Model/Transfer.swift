//
//  Transfer.swift
//  LocomoSwift
//

import Foundation

/// What a ``Transfer`` says about a connection.
public enum TransferType: UInt8, Hashable, Codable, Sendable {
    /// A good place to change.
    case recommended = 0
    /// The departing vehicle waits for the arriving one.
    case timed = 1
    /// Changing takes at least ``Transfer/minimumTime``.
    case minimumTime = 2
    case notPossible = 3
    /// Passengers stay on board: the vehicle goes on as another trip.
    case inSeat = 4
    /// The vehicle goes on as another trip, but passengers must get off and
    /// board again.
    case inSeatNotAllowed = 5
}

/// A rule for changing from a vehicle to another, from `transfers.txt`.
///
/// A rule with a station applies to all its platforms. One with a trip or a
/// route takes precedence over one with stops only.
public struct Transfer: FeedRow {
    public var fromStopID: LSID?
    public var toStopID: LSID?
    public var fromRouteID: LSID?
    public var toRouteID: LSID?
    public var fromTripID: LSID?
    public var toTripID: LSID?
    public var type = TransferType.recommended
    /// The time needed to change, in seconds.
    public var minimumTime: Int?

    public init() {}

    public static let fileName = "transfers.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("from_stop_id", \.fromStopID),
        .init("to_stop_id", \.toStopID),
        .init("from_route_id", \.fromRouteID),
        .init("to_route_id", \.toRouteID),
        .init("from_trip_id", \.fromTripID),
        .init("to_trip_id", \.toTripID),
        .init("transfer_type", \.type, .required),
        .init("min_transfer_time", \.minimumTime),
    ]
}

extension TransferType: FeedValue {}
