//
//  OnDemand.swift
//  LocomoSwift
//

import Foundation

/// The part of a stop time that concerns on-demand services, from the columns
/// of `stop_times.txt` that ordinary services leave empty.
///
/// Passengers ask for a vehicle at a stop, in a group of stops, or anywhere in a
/// zone. In the last two cases, the ``StopTime`` with the same ``id`` has an
/// empty ``StopTime/stopID`` and no time.
public struct OnDemandStopTime: Hashable, Identifiable, Sendable {
    public var tripID: LSID = ""
    public var stopSequenceNumber: UInt = 0
    /// See ``LocationGroup``.
    public var locationGroupID: LSID?
    /// See ``OnDemandZone``.
    public var zoneID: LSID?
    /// When the service starts.
    public var windowStart: ServiceTime?
    /// When the service ends.
    public var windowEnd: ServiceTime?
    /// How to book a vehicle to board here. See ``BookingRule``.
    public var pickupBookingRuleID: LSID?
    /// How to book a vehicle to get off here.
    public var dropOffBookingRuleID: LSID?

    public init() {}

    public var id: StopTime.ID { .init(tripID: tripID, stopSequenceNumber: stopSequenceNumber) }
}

/// A group of stops that an on-demand service serves, from
/// `location_groups.txt`.
public struct LocationGroup: FeedRow, Identifiable {
    /// The ``locationGroupID``.
    public var id: LSID { locationGroupID }
    public var locationGroupID: LSID = ""
    public var name: String?

    public init() {}

    public static let fileName = "location_groups.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("location_group_id", \.locationGroupID, .key),
        .init("location_group_name", \.name),
    ]
}

/// A stop of a ``LocationGroup``, from `location_group_stops.txt`.
public struct LocationGroupStop: FeedRow {
    public var locationGroupID: LSID = ""
    public var stopID: LSID = ""

    public init() {}

    public static let fileName = "location_group_stops.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("location_group_id", \.locationGroupID, .key),
        .init("stop_id", \.stopID, .key),
    ]
}

// MARK: - BookingRule

/// How long in advance a ``BookingRule`` requires to book.
public enum BookingType: UInt8, Hashable, Codable, Sendable {
    /// Right before leaving.
    case realTime = 0
    /// Up to the same day.
    case sameDay = 1
    /// At least one day before.
    case priorDays = 2
}

/// How to book an on-demand service, from `booking_rules.txt`.
public struct BookingRule: FeedRow, Identifiable {
    /// The ``bookingRuleID``.
    public var id: LSID { bookingRuleID }
    public var bookingRuleID: LSID = ""
    public var type: BookingType?
    /// The latest time to book, in minutes before the trip.
    public var minimumNotice: Int?
    /// The earliest time to book, in minutes before the trip.
    public var maximumNotice: Int?
    /// The last day to book, in days before the trip.
    public var lastDay: Int?
    /// The latest time to book on ``lastDay``.
    public var lastTime: ServiceTime?
    /// The first day to book, in days before the trip.
    public var startDay: Int?
    /// The earliest time to book on ``startDay``.
    public var startTime: ServiceTime?
    /// The service whose days count for ``lastDay`` and ``startDay``, such as
    /// working days, or `nil` if all days count.
    public var serviceID: LSID?
    public var message: String?
    /// The message for trips where booking is needed only to board.
    public var pickupMessage: String?
    /// The message for trips where booking is needed only to get off.
    public var dropOffMessage: String?
    public var phoneNumber: String?
    public var infoURL: URL?
    public var bookingURL: URL?

    public init() {}

    public static let fileName = "booking_rules.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("booking_rule_id", \.bookingRuleID, .key),
        .init("booking_type", \.type, .required),
        .init("prior_notice_duration_min", \.minimumNotice),
        .init("prior_notice_duration_max", \.maximumNotice),
        .init("prior_notice_last_day", \.lastDay),
        .init("prior_notice_last_time", \.lastTime),
        .init("prior_notice_start_day", \.startDay),
        .init("prior_notice_start_time", \.startTime),
        .init("prior_notice_service_id", \.serviceID),
        .init("message", \.message),
        .init("pickup_message", \.pickupMessage),
        .init("drop_off_message", \.dropOffMessage),
        .init("phone_number", \.phoneNumber),
        .init("info_url", \.infoURL),
        .init("booking_url", \.bookingURL),
    ]
}

extension BookingType: FeedValue {}

// MARK: - OnDemandZone

/// An area where an on-demand service picks passengers up or drops them off,
/// from `locations.geojson`.
public struct OnDemandZone: Hashable, Identifiable, Sendable {
    public struct Coordinate: Hashable, Sendable {
        public var latitude: Double
        public var longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    public struct Polygon: Hashable, Sendable {
        /// The outline. The first and last points are the same.
        public var outline: [Coordinate]
        /// The parts inside the outline that are not served.
        public var holes: [[Coordinate]]

        public init(outline: [Coordinate], holes: [[Coordinate]] = []) {
            self.outline = outline
            self.holes = holes
        }
    }

    /// The identifier that ``OnDemandStopTime/zoneID`` refers to.
    public var id: LSID
    public var name: String?
    public var details: String?
    public var polygons: [Polygon]

    public init(id: LSID, name: String? = nil, details: String? = nil, polygons: [Polygon]) {
        self.id = id
        self.name = name
        self.details = details
        self.polygons = polygons
    }

    /// Reads the zones of a GeoJSON file.
    ///
    /// - Throws: An error if the file or one of its zones is not valid.
    public static func zones(from data: Data) throws -> [OnDemandZone] {
        var log = FeedIssueLog(file: fileName, mode: .strict)
        return try zones(from: data, log: &log)
    }

    static let fileName = "locations.geojson"

    static func zones(from data: Data, log: inout FeedIssueLog) throws -> [OnDemandZone] {
        let features: [GeoJSON.Feature]
        do {
            features = try JSONDecoder().decode(GeoJSON.self, from: data).features
        } catch {
            try log.reject(.unreadableFile, reason: error)
            return []
        }
        return try features.compactMap { feature in
            if let zone = feature.zone { return zone }
            try log.reject(.skippedRow, value: feature.id)
            return nil
        }
    }
}

/// The part of the GeoJSON format that GTFS uses.
private struct GeoJSON: Decodable {
    let features: [Feature]

    struct Feature: Decodable {
        let id: String?
        let zone: OnDemandZone?

        private enum Key: String, CodingKey { case id, properties, geometry }
        private enum Property: String, CodingKey { case name = "stop_name", details = "stop_desc" }
        private enum Geometry: String, CodingKey { case type, coordinates }

        /// Never fails, so that a bad zone does not take the others with it.
        init(from decoder: any Decoder) throws {
            let feature = try? decoder.container(keyedBy: Key.self)
            // GeoJSON also allows numbers, which GTFS does not.
            id = (try? feature?.decode(String.self, forKey: .id))
                ?? (try? feature?.decode(Int.self, forKey: .id)).map(String.init)
            guard let id, let polygons = try? feature.flatMap({ try Self.polygons(in: $0) }) else {
                zone = nil
                return
            }
            let properties = try? feature?.nestedContainer(keyedBy: Property.self, forKey: .properties)
            zone = OnDemandZone(
                id: id,
                name: try? properties?.decodeIfPresent(String.self, forKey: .name),
                details: try? properties?.decodeIfPresent(String.self, forKey: .details),
                polygons: polygons
            )
        }

        private static func polygons(in feature: KeyedDecodingContainer<Key>) throws -> [OnDemandZone.Polygon]? {
            let geometry = try feature.nestedContainer(keyedBy: Geometry.self, forKey: .geometry)
            let polygons: [[[[Double]]]]
            switch try geometry.decode(String.self, forKey: .type) {
            case "Polygon": polygons = [try geometry.decode([[[Double]]].self, forKey: .coordinates)]
            case "MultiPolygon": polygons = try geometry.decode([[[[Double]]]].self, forKey: .coordinates)
            default: return nil
            }
            // A position is a longitude, a latitude, and possibly an altitude.
            guard polygons.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.allSatisfy { $0.count >= 2 } } }) else { return nil }
            return polygons.map { rings in
                let rings = rings.map { $0.map { OnDemandZone.Coordinate(latitude: $0[1], longitude: $0[0]) } }
                return OnDemandZone.Polygon(outline: rings[0], holes: Array(rings.dropFirst()))
            }
        }
    }
}
