//
//  Agencies.swift
//  RailMapAPI
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation

// MARK: AgencyField

/// Describes the various fields found within an ``Agency`` record or header.
///
/// `AgencyField`s are generally members of `Set`s that enumerate
/// the fields found within an ``Agency`` record or header. The following,
/// for example, returns the `Set` of agency fields found within
/// the `myAgencies` feed header:
/// ```swift
///   let fields = myAgencies.headerFields
/// ```
///
/// Should you need it, use `rawValue` to obtain the GTFS agency field name
/// associated with an `AgencyField` value as a `String`:
/// ```swift
///   let gtfsField = AgencyField.locale.rawValue  //  Returns "agency_lang"
/// ```
public enum AgencyField: String, Hashable, Sendable {
  /// Agency ID field.
  case agencyID = "agency_id"
  /// Agency name field.
  case name = "agency_name"
  /// Agency URL field.
  case url = "agency_url"
  /// Agency time zone field.
  case timeZone = "agency_timezone"
  /// Agency locale field.
  case locale = "agency_lang"
  /// Agency phone number field.
  case phone = "agency_phone"
  /// Agency fare URL field.
  case fareURL = "agency_fare_url"
  /// Agency email address field.
  case email = "agency_email"
    /// Used when a nonstandard field is found within a GTFS feed.
    case nonstandard = "nonstandard"
}

// MARK: - Agency

/// A representation of an Agency record.
public struct Agency: Hashable, Identifiable, Sendable {
    
  /// A globally unique identifier. Because GTFS does not guarantee
  /// that IDs will be unique
  public let id: UUID
  /// The agency brand ID. This ID is usually synonymous with the
  /// agency itself. But in the event that multiple services are contained
  /// within the same dataset, this ID can be used to uniquely identify
  /// each.
  public var agencyID: String?
  /// The full name of the agency.
  public var name: String = ""
  /// Agency URL.
  public var url: URL = URL(string: "https://unnamed.com")!
  /// Agency time zone.
  public var timeZone: TimeZone = TimeZone(identifier: "UTC")!
  /// Agency locale.
  public var locale: Locale?
  /// Agency phone number.
  public var phone: String?
  /// Agency fare URL.
  public var fareURL: URL?
  /// Agency email address.
  public var email: String?
    public var nonstandard: String? = nil

  /// A `Set` that enumerates the fields that must appear within an ``Agency``
    /// record.
  public static let requiredFields: Set<AgencyField>
    = [.name, .url, .timeZone]
  /// A `Set` that enumerates the fields that may be conditionally required
    /// to appear within an ``Agency`` record.
  public static let conditionallyRequiredFields: Set<AgencyField>
    = [.agencyID]
  /// A `Set` that enumerates the fields that may optionally appear within an
    /// ``Agency`` record.
  public static let optionalFields: Set<AgencyField>
    = [.locale, .phone, .fareURL, .email]

  /// Basic init.
  public init(
        agencyID: String? = nil,
        name: String = "",
        url: URL = URL(string: "https://unnamed.com")!,
        timeZone: TimeZone = TimeZone(identifier: "UTC")!,
        locale: Locale? = nil,
        phone: String? = nil,
        fareURL: URL? = nil,
        email: String? = nil
    ) {
    self.id = UUID()
    self.agencyID = agencyID
    self.name = name
    self.url = url
    self.timeZone = timeZone
    self.locale = locale
    self.phone = phone
    self.fareURL = fareURL
    self.email = email
  }

    /// Init from a record.
    public init(from record: String, using headerFields: [AgencyField]) throws {
        self.init()
        var log = FeedIssueLog(file: "agency.txt", mode: .strict)
        try CSVByteReader.readRecord(record, count: headerFields.count) { index, field, values in
            try assign(field, to: headerFields[index], values, &log)
        }
    }

    /// Stores the value of one field.
    fileprivate mutating func assign(
        _ field: CSVByteReader.Field, to column: AgencyField, _ values: CSVByteReader, _ log: inout FeedIssueLog
    ) throws {
        switch column {
        case .agencyID: agencyID = values.optionalString(field)
        case .name: name = values.string(field)
        case .url:
            let text = values.trimmed(field)
            if let value = URL(string: text) {
                url = value
            } else {
                try log.reject(.invalidValue, column: column.rawValue, value: text, error: LSAssignError.invalidValue)
            }
        case .timeZone:
            let text = values.trimmed(field)
            if let value = TimeZone(identifier: text) {
                timeZone = value
            } else {
                try log.reject(.invalidValue, column: column.rawValue, value: text, error: LSAssignError.invalidValue)
            }
        case .locale: locale = values.isBlank(field) ? nil : Locale(identifier: values.trimmed(field))
        case .phone: phone = values.optionalString(field)
        case .fareURL: fareURL = try values.optional(field, column, &log, URL.init(string:))
        case .email: email = values.optionalString(field)
        case .nonstandard: break
        }
    }
}

extension Agency: Equatable {
  
    public static func == (leftHand: Agency, rightHand: Agency) -> Bool {
    return
            leftHand.agencyID == rightHand.agencyID &&
            leftHand.name == rightHand.name &&
            leftHand.url == rightHand.url &&
            leftHand.timeZone == rightHand.timeZone &&
            leftHand.locale == rightHand.locale &&
            leftHand.phone == rightHand.phone &&
            leftHand.fareURL == rightHand.fareURL &&
            leftHand.email == rightHand.email
  }
    
}

extension Agency: CustomStringConvertible {
  
    public var description: String {
    return "Agency: \(self.name)"
  }
    
}

extension Agency: CustomDebugStringConvertible {
    
    public var debugDescription: String {
        return "Agency"
    }
    
}

// MARK: - Agencies

/// A representation of a complete Agency dataset.
public struct Agencies: Identifiable, RandomAccessCollection, Sendable {
    public var startIndex: Int {
        return agencies.startIndex
    }
    
    public var endIndex: Int {
        return agencies.endIndex
    }
    
    public var agencies: [Agency] = []
    
    /// A globally unique identifier.
    public let id = UUID()
    
    /// Header fields.
    public var headerFields: [AgencyField] = []
    
    public var hasRequiredFields: Bool {
        return Agency.requiredFields.isSubset(of: headerFields)
    }
    
    public var hasConditionallyRequiredFields: Bool {
        return Agency.conditionallyRequiredFields.isSubset(of: headerFields)
    }
    
    public var hasRequiredAgencyIDs: Bool {
        if agencies.count > 0 {
            return agencies.allSatisfy { $0.agencyID != nil }
        }
        return true
    }
    
    public var hasMatchingTimeZones: Bool {
        if agencies.count > 0 {
            return agencies.dropFirst().allSatisfy {
                $0.timeZone == agencies.first?.timeZone
            }
        }
        return true
    }
    
    public var isValid: Bool {
        return hasRequiredFields && hasRequiredAgencyIDs && hasMatchingTimeZones
    }
    
    public subscript(index: Int) -> Agency {
        get {
            return agencies[index]
        }
        set(newValue) {
            agencies[index] = newValue
        }
    }
    
    mutating func add(_ agency: Agency) {
        self.agencies.append(agency)
    }
    
    mutating func remove(_ agency: Agency) {
    }
    
    public init<S: Sequence>(_ sequence: S) where S.Iterator.Element == Agency {
        for agency in sequence {
            self.add(agency)
        }
    }
    
    /// Initialize agencies dataset from a CSV string.
    ///
    /// - Throws: The first malformed row or value. ``Feed`` can load the rest of
    ///   a damaged file instead, see ``Feed/LoadingMode/lenient``.
    public init(from content: String) throws {
        var log = FeedIssueLog(file: "agency.txt", mode: .strict)
        try self.init(from: content, log: &log)
    }

    init(from content: String, log: inout FeedIssueLog) throws {
        // Agencies of a feed share one time zone: use it to fill the gaps.
        var hasTimeZone: [Bool] = []
        var rowHasTimeZone = false
        (headerFields, agencies) = try CSVByteReader.readTable(
            content, keys: [], expected: [.name, .url, .timeZone], log: &log,
            makeRow: {
                rowHasTimeZone = false
                return Agency()
            },
            assign: { agency, column, field, values, log in
                try agency.assign(field, to: column, values, &log)
                if column == .timeZone { rowHasTimeZone = TimeZone(identifier: values.trimmed(field)) != nil }
            },
            finish: { _ in hasTimeZone.append(rowHasTimeZone) }
        )
        guard let known = hasTimeZone.firstIndex(of: true) else { return }
        for index in agencies.indices where !hasTimeZone[index] {
            agencies[index].timeZone = agencies[known].timeZone
        }
    }

    /// Initialize agencies dataset from file.
    public init(from url: URL) throws {
        try self.init(from: String(contentsOf: url, encoding: .utf8))
    }
}

extension Agencies: ExpressibleByArrayLiteral {
    
  public init(arrayLiteral elements: Agency...) {
    self.init(elements)
  }
    
}

extension Agencies {
    init(_ agencies: [Agency]) {
        self.agencies = agencies
    }
}
