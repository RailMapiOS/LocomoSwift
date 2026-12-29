//
//  Pathway.swift
//  LocomoSwift
//

import Foundation

/// The kind of a ``Pathway``.
public enum PathwayMode: UInt8, Hashable, Codable, Sendable {
    case walkway = 1
    case stairs = 2
    case movingSidewalk = 3
    case escalator = 4
    case elevator = 5
    /// A gate where passengers show their ticket.
    case fareGate = 6
    /// A gate to leave the area that requires a ticket.
    case exitGate = 7
}

/// A way between two places of a station, from `pathways.txt`.
public struct Pathway: FeedRow, Identifiable {
    /// The ``pathwayID``.
    public var id: LSID { pathwayID }
    public var pathwayID: LSID = ""
    /// A platform, an entrance, or another place of the station: see
    /// ``Stop/locationType``.
    public var fromStopID: LSID = ""
    public var toStopID: LSID = ""
    public var mode: PathwayMode?
    public var isBidirectional = false
    /// In meters.
    public var length: Double?
    /// In seconds.
    public var traversalTime: Int?
    /// Negative when the stairs go down.
    public var stairCount: Int?
    /// The steepest slope, such as 0.083 for 8.3%. Negative when it goes down.
    public var maximumSlope: Double?
    /// In meters.
    public var minimumWidth: Double?
    /// What the signs to follow say.
    public var signpostedAs: String?
    /// What the signs to follow say in the opposite direction.
    public var reversedSignpostedAs: String?

    public init() {}

    public static let fileName = "pathways.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("pathway_id", \.pathwayID, .key),
        .init("from_stop_id", \.fromStopID, .key),
        .init("to_stop_id", \.toStopID, .key),
        .init("pathway_mode", \.mode, .required),
        .init("is_bidirectional", \.isBidirectional, .required),
        .init("length", \.length),
        .init("traversal_time", \.traversalTime),
        .init("stair_count", \.stairCount),
        .init("max_slope", \.maximumSlope),
        .init("min_width", \.minimumWidth),
        .init("signposted_as", \.signpostedAs),
        .init("reversed_signposted_as", \.reversedSignpostedAs),
    ]
}

/// A level of a station, from `levels.txt`. See ``Stop/levelID``.
public struct StationLevel: FeedRow, Identifiable {
    /// The ``levelID``.
    public var id: LSID { levelID }
    public var levelID: LSID = ""
    /// The position of the level: 0 is the ground, and negative is below.
    public var index: Double?
    public var name: String?

    public init() {}

    public static let fileName = "levels.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("level_id", \.levelID, .key),
        .init("level_index", \.index, .required),
        .init("level_name", \.name),
    ]
}

extension PathwayMode: FeedValue {}
