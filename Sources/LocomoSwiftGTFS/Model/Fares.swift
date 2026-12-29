//
//  Fares.swift
//  LocomoSwift
//
//  GTFS describes fares in two ways, and a feed may use both. The first one is
//  `FareAttribute` and `FareRule`; all the other types belong to the second.
//

import Foundation

// MARK: - First version

/// When a ``FareAttribute`` is paid.
public enum FarePaymentMethod: UInt8, Hashable, Codable, Sendable {
    case onBoard = 0
    case beforeBoarding = 1
}

/// A fare, from `fare_attributes.txt`. A ``FareRule`` tells where it applies.
public struct FareAttribute: FeedRow, Identifiable {
    /// The ``fareID``.
    public var id: LSID { fareID }
    public var fareID: LSID = ""
    public var price: Decimal = 0
    /// The ISO 4217 code of the currency, such as `EUR`.
    public var currency: String = ""
    public var paymentMethod: FarePaymentMethod?
    /// How many times passengers can change vehicles, or `nil` if there is no
    /// limit.
    public var transfers: Int?
    public var agencyID: LSID?
    /// How long passengers can change vehicles, in seconds.
    public var transferDuration: Int?

    public init() {}

    public static let fileName = "fare_attributes.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("fare_id", \.fareID, .key),
        .init("price", \.price, .key),
        .init("currency_type", \.currency, .required),
        .init("payment_method", \.paymentMethod, .required),
        .init("transfers", \.transfers, .required),
        .init("agency_id", \.agencyID),
        .init("transfer_duration", \.transferDuration),
    ]
}

/// Where a ``FareAttribute`` applies, from `fare_rules.txt`.
///
/// Zones are those of ``Stop/zoneID``.
public struct FareRule: FeedRow {
    public var fareID: LSID = ""
    public var routeID: LSID?
    public var originZoneID: LSID?
    public var destinationZoneID: LSID?
    /// A zone that the passenger goes through. A fare with several of these
    /// rules requires all the zones.
    public var containedZoneID: LSID?

    public init() {}

    public static let fileName = "fare_rules.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("fare_id", \.fareID, .key),
        .init("route_id", \.routeID),
        .init("origin_id", \.originZoneID),
        .init("destination_id", \.destinationZoneID),
        .init("contains_id", \.containedZoneID),
    ]
}

// MARK: - Products

/// A ticket or a fare that can be bought, from `fare_products.txt`.
///
/// Several rows can share a ``fareProductID``, with a price for each rider
/// category and fare media.
public struct FareProduct: FeedRow {
    public var fareProductID: LSID = ""
    public var name: String?
    /// The ``RiderCategory`` that can buy it, or `nil` for all of them.
    public var riderCategoryID: LSID?
    /// The ``FareMedia`` that holds it, or `nil` if it is not known.
    public var fareMediaID: LSID?
    /// The price, which is negative for a discount.
    public var amount: Decimal = 0
    /// The ISO 4217 code of the currency, such as `EUR`.
    public var currency: String = ""

    public init() {}

    public static let fileName = "fare_products.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("fare_product_id", \.fareProductID, .key),
        .init("fare_product_name", \.name),
        .init("rider_category_id", \.riderCategoryID),
        .init("fare_media_id", \.fareMediaID),
        .init("amount", \.amount, .key),
        .init("currency", \.currency, .required),
    ]
}

/// The kind of a ``FareMedia``.
public enum FareMediaType: UInt8, Hashable, Codable, Sendable {
    /// No media, such as cash paid to the driver.
    case noMedia = 0
    case paperTicket = 1
    case transitCard = 2
    /// A contactless bank card.
    case bankCard = 3
    case mobileApp = 4
}

/// What holds a ticket, from `fare_media.txt`.
public struct FareMedia: FeedRow, Identifiable {
    /// The ``fareMediaID``.
    public var id: LSID { fareMediaID }
    public var fareMediaID: LSID = ""
    public var name: String?
    public var type: FareMediaType?

    public init() {}

    public static let fileName = "fare_media.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("fare_media_id", \.fareMediaID, .key),
        .init("fare_media_name", \.name),
        .init("fare_media_type", \.type, .required),
    ]
}

/// A category of passengers, such as students, from `rider_categories.txt`.
public struct RiderCategory: FeedRow, Identifiable {
    /// The ``riderCategoryID``.
    public var id: LSID { riderCategoryID }
    public var riderCategoryID: LSID = ""
    public var name: String = ""
    /// Whether this is the main category, such as adults.
    public var isDefault = false
    /// A page that tells who belongs to the category.
    public var eligibilityURL: URL?

    public init() {}

    public static let fileName = "rider_categories.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("rider_category_id", \.riderCategoryID, .key),
        .init("rider_category_name", \.name, .required),
        .init("is_default_fare_category", \.isDefault, .required),
        .init("eligibility_url", \.eligibilityURL),
    ]
}

// MARK: - Rules

/// The product needed to travel on one vehicle, from `fare_leg_rules.txt`.
public struct FareLegRule: FeedRow {
    /// The group that ``FareTransferRule`` refers to.
    public var legGroupID: LSID?
    /// See ``FareNetwork``.
    public var networkID: LSID?
    /// See ``FareArea``.
    public var fromAreaID: LSID?
    public var toAreaID: LSID?
    /// See ``FareTimeframe``.
    public var fromTimeframeGroupID: LSID?
    public var toTimeframeGroupID: LSID?
    public var fareProductID: LSID = ""
    /// Among the rules that match, those with the highest priority apply.
    ///
    /// If the file has priorities, an empty field in a rule matches everything.
    /// Otherwise, it matches only what no other rule names.
    public var priority: Int?

    public init() {}

    public static let fileName = "fare_leg_rules.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("leg_group_id", \.legGroupID),
        .init("network_id", \.networkID),
        .init("from_area_id", \.fromAreaID),
        .init("to_area_id", \.toAreaID),
        .init("from_timeframe_group_id", \.fromTimeframeGroupID),
        .init("to_timeframe_group_id", \.toTimeframeGroupID),
        .init("fare_product_id", \.fareProductID, .key),
        .init("rule_priority", \.priority),
    ]
}

/// Two legs that count as one for ``FareLegRule``, from
/// `fare_leg_join_rules.txt`.
public struct FareLegJoinRule: FeedRow {
    public var fromNetworkID: LSID = ""
    public var toNetworkID: LSID = ""
    /// The stop or station where the first leg ends, or `nil` for any.
    public var fromStopID: LSID?
    /// The stop or station where the second leg starts, or `nil` for any.
    public var toStopID: LSID?

    public init() {}

    public static let fileName = "fare_leg_join_rules.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("from_network_id", \.fromNetworkID, .key),
        .init("to_network_id", \.toNetworkID, .key),
        .init("from_stop_id", \.fromStopID),
        .init("to_stop_id", \.toStopID),
    ]
}

/// What ``FareTransferRule/durationLimit`` measures.
public enum FareDurationLimitType: UInt8, Hashable, Codable, Sendable {
    /// From the departure of the first leg to the arrival of the last one.
    case departureToArrival = 0
    /// From the departure of the first leg to the departure of the last one.
    case departureToDeparture = 1
    /// From the arrival of the first leg to the departure of the last one.
    case arrivalToDeparture = 2
    /// From the arrival of the first leg to the arrival of the last one.
    case arrivalToArrival = 3
}

/// What passengers pay when a ``FareTransferRule`` applies.
public enum FareTransferType: UInt8, Hashable, Codable, Sendable {
    /// The first leg and the transfer.
    case firstLegAndTransfer = 0
    /// Both legs and the transfer.
    case bothLegsAndTransfer = 1
    /// The transfer only.
    case transferOnly = 2
}

/// The price of a change between two legs, from `fare_transfer_rules.txt`.
public struct FareTransferRule: FeedRow {
    /// See ``FareLegRule/legGroupID``.
    public var fromLegGroupID: LSID?
    public var toLegGroupID: LSID?
    /// How many changes in a row the rule applies to, or -1 if there is no limit.
    public var transferCount: Int?
    /// In seconds.
    public var durationLimit: Int?
    public var durationLimitType: FareDurationLimitType?
    public var type: FareTransferType?
    /// The product needed for the change, or `nil` if it is free.
    public var fareProductID: LSID?

    public init() {}

    public static let fileName = "fare_transfer_rules.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("from_leg_group_id", \.fromLegGroupID),
        .init("to_leg_group_id", \.toLegGroupID),
        .init("transfer_count", \.transferCount),
        .init("duration_limit", \.durationLimit),
        .init("duration_limit_type", \.durationLimitType),
        .init("fare_transfer_type", \.type, .required),
        .init("fare_product_id", \.fareProductID),
    ]
}

/// A period of the day when some fares apply, from `timeframes.txt`.
public struct FareTimeframe: FeedRow {
    /// Several rows can share this identifier.
    public var groupID: LSID = ""
    /// The start, which is included.
    public var startTime = ServiceTime(seconds: 0)
    /// The end, which is not included.
    public var endTime = ServiceTime(hour: 24, minute: 0)
    /// The days concerned: see ``Feed/activeServices(on:)``.
    public var serviceID: LSID = ""

    public init() {}

    public static let fileName = "timeframes.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("timeframe_group_id", \.groupID, .key),
        .init("start_time", \.startTime),
        .init("end_time", \.endTime),
        .init("service_id", \.serviceID, .key),
    ]
}

// MARK: - Areas and networks

/// A group of stops with the same fares, from `areas.txt`.
public struct FareArea: FeedRow, Identifiable {
    /// The ``areaID``.
    public var id: LSID { areaID }
    public var areaID: LSID = ""
    public var name: String?

    public init() {}

    public static let fileName = "areas.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("area_id", \.areaID, .key),
        .init("area_name", \.name),
    ]
}

/// A stop of a ``FareArea``, from `stop_areas.txt`.
public struct FareAreaStop: FeedRow {
    public var areaID: LSID = ""
    /// A stop, or a station with all its platforms.
    public var stopID: LSID = ""

    public init() {}

    public static let fileName = "stop_areas.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("area_id", \.areaID, .key),
        .init("stop_id", \.stopID, .key),
    ]
}

/// A group of routes with the same fares, from `networks.txt`.
///
/// Some feeds have no such file, and give ``Route/networkID`` instead.
public struct FareNetwork: FeedRow, Identifiable {
    /// The ``networkID``.
    public var id: LSID { networkID }
    public var networkID: LSID = ""
    public var name: String?

    public init() {}

    public static let fileName = "networks.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("network_id", \.networkID, .key),
        .init("network_name", \.name),
    ]
}

/// A route of a ``FareNetwork``, from `route_networks.txt`.
public struct FareNetworkRoute: FeedRow {
    public var networkID: LSID = ""
    public var routeID: LSID = ""

    public init() {}

    public static let fileName = "route_networks.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("network_id", \.networkID, .key),
        .init("route_id", \.routeID, .key),
    ]
}

extension FarePaymentMethod: FeedValue {}
extension FareMediaType: FeedValue {}
extension FareDurationLimitType: FeedValue {}
extension FareTransferType: FeedValue {}
