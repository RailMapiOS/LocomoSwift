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
public enum StopField: String, Hashable, KeyPathVending, Sendable {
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

  internal var path: AnyKeyPath {
    switch self {
    case .stopID: return \Stop.stopID
    case .code: return \Stop.code
    case .name: return \Stop.name
    case .details: return \Stop.details
    case .latitude: return \Stop.latitude
    case .longitude: return \Stop.longitude
    case .zoneID: return \Stop.zoneID
    case .url: return \Stop.url
    case .locationType: return \Stop.locationType
    case .parentStationID: return \Stop.parentStationID
    case .timeZone: return \Stop.timeZone
    case .accessibility: return \Stop.accessibility
    case .levelID: return \Stop.levelID
    case .platformCode: return \Stop.platformCode
        case .nonstandard: return \Stop.nonstandard
    }
  }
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

  init(from record: String, using headers: [StopField]) throws {
    do {
      let fields = try record.readRecord()
      if fields.count != headers.count {
        throw LSError.headerRecordMismatch
      }
      for (index, header) in headers.enumerated() {
        let field = fields[index]
        switch header {
        case .stopID:
          try field.assignStringTo(&self, for: header)
        case .code, .name, .details, .zoneID, .parentStationID,
                        .levelID, .platformCode:
          try field.assignOptionalStringTo(&self, for: header)
        case .url:
          try field.assignOptionalURLTo(&self, for: header)
        case .timeZone:
          try field.assignOptionalTimeZoneTo(&self, for: header)
        case .latitude, .longitude:
          try field.assignOptionalDoubleTo(&self, for: header)
        case .locationType:
          self.locationType = Stop.stopLocationTypeFrom(string: field.trimmingCharacters(in: .whitespaces))
        case .accessibility:
          self.accessibility = Stop.accessibilityFrom(string: field.trimmingCharacters(in: .whitespaces))
                case .nonstandard:
                    continue
        }
      }
    } catch let error {
      throw error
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
  public init(from content: String) throws {
    let records = content.splitRecords()

    if records.count <= 1 { return }
    let headerRecord = String(records[0])
    self.headerFields = try headerRecord.readHeader()

    self.stops.reserveCapacity(records.count - 1)
    for stopRecord in records[1 ..< records.count] {
      let stop = try Stop(from: String(stopRecord), using: headerFields)
      self.add(stop)
    }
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
