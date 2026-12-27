//
//  Stop.swift
//  RailMapAPI
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation

// MARK: StopField

/// Describes the various fields found within a ``Stop`` record or header.
///
/// `StopField`s are generally members of `Set`s that enumerate
/// the fields found within a ``Stop`` record or header. The following,
/// for example, returns the `Set` of route fields found within
/// the `myStops` feed header:
/// ```swift
///   let fields = myStops.headerFields
/// ```
///
/// Should you need it, use `rawValue` to obtain the GTFS stop field name
/// associated with an `StopField` value as a `String`:
/// ```swift
///   let gtfsField = RouteField.details.rawValue  //  Returns "route_desc"
/// ```
public enum StopField: String, Hashable, Sendable {
  /// Stop ID field.
  case stopID = "stop_id"
  /// Stop code field.
  case code = "stop_code"
  /// Stop name field.
  case name = "stop_name"
  /// Stop details field.
  case details = "stop_desc"
  /// Stop latitude field.
  case latitude = "stop_lat"
  /// Stop longitude field.
  case longitude = "stop_lon"
  /// Stop zone ID field.
  case zoneID = "zone_id"
  /// Stop URL field.
  case url = "stop_url"
  /// Stop location type field.
  case locationType = "location_type"
  /// Stop parent station ID field.
  case parentStationID = "parent_station"
  /// Stop timezone field.
  case timeZone = "stop_timezone"
  /// Stop accessibility field.
  case accessibility = "wheelchair_boarding"
  /// Stop level ID field.
  case levelID = "level_id"
  /// Stop platform code field.
  case platformCode = "platform_code"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

/// - Tag: StopCode
public typealias StopCode = String

/// - Tag: StopLocationType
public enum StopLocationType: UInt, Hashable, Sendable {
  case stopOrPlatform = 0
  case station = 1
  case entranceOrExit = 2
  case genericNode = 3
  case boardingArea = 4
}

/// - Tag: Accessibility
public enum Accessibility: UInt, Hashable, Sendable {
  case unknownOrInherits = 0
  case partialOrFull = 1
  case none = 2
}

/// A representation of a single Stop record.
public struct Stop: Hashable, Identifiable, Sendable {
  public let id = UUID()
  public var stopID: LSID = ""
  public var code: StopCode?
  public var name: String?
  public var details: String?
  public var latitude: Double?
  public var longitude: Double?
  public var zoneID: LSID?
  public var url: URL?
  public var locationType: StopLocationType?
  public var parentStationID: LSID?
  public var timeZone: TimeZone?
  public var accessibility: Accessibility?
  public var levelID: LSID?
  public var platformCode: String?
    public var nonstandard: String? = nil

  public init(
        stopID: LSID = "Unidentified stop",
        code: StopCode? = nil,
        name: String? = nil,
        details: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        zoneID: LSID? = nil,
        url: URL? = nil,
        locationType: StopLocationType? = nil,
        parentStationID: LSID? = nil,
        timeZone: TimeZone? = nil,
        accessibility: Accessibility? = nil,
        levelID: LSID? = nil,
        platformCode: String? = nil
    ) {
    self.stopID = stopID
    self.code = code
    self.name = name
    self.details = details
    self.latitude = latitude
    self.longitude = longitude
    self.zoneID = zoneID
    self.url = url
    self.locationType = locationType
    self.parentStationID = parentStationID
    self.timeZone = timeZone
    self.accessibility = accessibility
    self.levelID = levelID
    self.platformCode = platformCode
  }

  public static let requiredFields: Set =
    [StopField.stopID]

    /// Stores the value of one field.
    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: StopField, _ values: CSVByteReader, _ log: inout FeedIssueLog
    ) throws {
        switch column {
        case .stopID: stopID = values.string(field)
        case .code: code = values.optionalString(field)
        case .name: name = values.optionalString(field)
        case .details: details = values.optionalString(field)
        case .latitude: latitude = try values.optional(field, column, &log) { Double($0) }
        case .longitude: longitude = try values.optional(field, column, &log) { Double($0) }
        case .zoneID: zoneID = values.optionalString(field)
        case .url: url = try values.optional(field, column, &log, URL.init(string:))
        case .locationType:
            locationType = Stop.stopLocationTypeFrom(string: values.trimmed(field))
            if locationType == nil, !values.isBlank(field) {
                log.record(.invalidValue, column: column.rawValue, value: values.string(field))
            }
        case .parentStationID: parentStationID = values.optionalString(field)
        case .timeZone: timeZone = try values.optional(field, column, &log, TimeZone.init(identifier:))
        case .accessibility:
            accessibility = Stop.accessibilityFrom(string: values.trimmed(field))
            if accessibility == nil, !values.isBlank(field) {
                log.record(.invalidValue, column: column.rawValue, value: values.string(field))
            }
        case .levelID: levelID = values.optionalString(field)
        case .platformCode: platformCode = values.optionalString(field)
        case .nonstandard: break
        }
    }

  public static func stopLocationTypeFrom(string: String)
        -> StopLocationType? {
    if let rawValue = UInt(string) {
      return StopLocationType(rawValue: rawValue)
    } else {
      return nil
    }
  }

  public static func accessibilityFrom(string: String) -> Accessibility? {
    if let rawValue = UInt(string) {
      return Accessibility(rawValue: rawValue)
    } else {
      return nil
    }
  }

  private static let requiredHeaders: Set =
    [StopField.stopID]
}

extension Stop: Equatable {
  public static func == (lhs: Stop, rhs: Stop) -> Bool {
    return
      lhs.stopID == rhs.stopID &&
      lhs.code == rhs.code &&
      lhs.name == rhs.name &&
      lhs.details == rhs.details &&
      lhs.latitude == rhs.latitude &&
      lhs.longitude == rhs.longitude &&
      lhs.zoneID == rhs.zoneID &&
      lhs.url == rhs.url &&
      lhs.locationType == rhs.locationType &&
      lhs.parentStationID == rhs.parentStationID &&
      lhs.timeZone == rhs.timeZone &&
      lhs.accessibility == rhs.accessibility &&
      lhs.levelID == rhs.levelID &&
      lhs.platformCode == rhs.platformCode
  }
}

extension Stop: CustomStringConvertible {
    public var description: String {
    return "Stop: \(self.stopID)"
  }
}

// MARK: - Stops

/// A representation of a complete Stops dataset.
public struct Stops: Identifiable, Sendable {
  public let id = UUID()
  public var headerFields = [StopField]()
  public var stops = [Stop]()

  subscript(index: Int) -> Stop {
    get {
      return stops[index]
    }
    set(newValue) {
      stops[index] = newValue
    }
  }

  mutating func add(_ stop: Stop) {
    // TODO: Add to header fields supported by this collection
    self.stops.append(stop)
  }

  mutating func remove(_ stop: Stop) {
  }

  init<S: Sequence>(_ sequence: S)
  where S.Iterator.Element == Stop {
    for stop in sequence {
      self.add(stop)
    }
  }

    /// Initialize stops dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "stops.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        (headerFields, stops) = try CSVByteReader.readTable(
            content, keys: [.stopID], expected: [.name, .latitude, .longitude], log: &log,
            makeRow: { Stop(stopID: "") },
            assign: { try $0.assign($2, to: $1, $3, &$4) }
        )
    }

  /// Initialize stops dataset from file.
  init(from url: URL) throws {
    try self.init(from: String(contentsOf: url, encoding: .utf8))
  }
}

extension Stops: Sequence {
  public typealias Iterator = IndexingIterator<[Stop]>

  public func makeIterator() -> Iterator {
    return stops.makeIterator()
  }
}

extension Stops {
    public init(_ stops: [Stop]) {
        self.stops = stops
    }
}
