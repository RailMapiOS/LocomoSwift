//
//  FeedInfo.swift
//  LocomoSwift
//

import Foundation

/// Who publishes a feed, and for which period, from `feed_info.txt`.
public struct FeedInfo: FeedRow {
    public var publisherName: String?
    public var publisherURL: URL?
    /// The language of the texts of the feed, such as `fr`. It is `mul` if there
    /// are several.
    public var language: String?
    /// The language to choose when that of the passenger is not known.
    public var defaultLanguage: String?
    /// The first day with a complete schedule.
    public var startDate: ServiceDate?
    /// The last day with a complete schedule.
    public var endDate: ServiceDate?
    public var version: String?
    public var contactEmail: String?
    public var contactURL: URL?

    public init() {}

    public static let fileName = "feed_info.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("feed_publisher_name", \.publisherName, .required),
        .init("feed_publisher_url", \.publisherURL, .required),
        .init("feed_lang", \.language, .required),
        .init("default_lang", \.defaultLanguage),
        .init("feed_start_date", \.startDate),
        .init("feed_end_date", \.endDate),
        .init("feed_version", \.version),
        .init("feed_contact_email", \.contactEmail),
        .init("feed_contact_url", \.contactURL),
    ]
}

/// An organization to credit, from `attributions.txt`.
///
/// It is credited for the whole feed unless an agency, a route, or a trip is
/// given.
public struct Attribution: FeedRow {
    public var attributionID: LSID?
    public var agencyID: LSID?
    public var routeID: LSID?
    public var tripID: LSID?
    public var organizationName: String = ""
    public var isProducer = false
    public var isOperator = false
    public var isAuthority = false
    public var url: URL?
    public var email: String?
    public var phone: String?

    public init() {}

    public static let fileName = "attributions.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("attribution_id", \.attributionID),
        .init("agency_id", \.agencyID),
        .init("route_id", \.routeID),
        .init("trip_id", \.tripID),
        .init("organization_name", \.organizationName, .key),
        .init("is_producer", \.isProducer),
        .init("is_operator", \.isOperator),
        .init("is_authority", \.isAuthority),
        .init("attribution_url", \.url),
        .init("attribution_email", \.email),
        .init("attribution_phone", \.phone),
    ]
}

/// The license of a feed or of one of its files, from `licenses.txt`.
public struct FeedLicense: FeedRow {
    /// The file concerned, without its extension. If `nil`, the license applies
    /// to every file that has none of its own.
    public var tableName: String?
    /// The identifier of a well-known license, such as `CC-BY-4.0`. See the
    /// [SPDX list](https://spdx.org/licenses/).
    public var spdxID: String?
    /// The text of another license.
    public var customURL: URL?

    public init() {}

    public static let fileName = "licenses.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("licensed_table_name", \.tableName),
        .init("license_spdx_id", \.spdxID),
        .init("custom_license_url", \.customURL),
    ]
}

/// The translation of a text of the feed, from `translations.txt`.
///
/// It applies to one record, given by ``recordID``, or to every field whose
/// value is ``fieldValue``.
public struct Translation: FeedRow {
    /// The file that contains the text, without its extension, such as `stops`.
    public var tableName: String = ""
    /// The GTFS name of the column, such as `stop_name`.
    public var fieldName: String = ""
    public var language: String = ""
    public var translation: String = ""
    /// The first identifier of the record, such as a stop identifier.
    public var recordID: LSID?
    /// The second identifier of the record: for `stop_times`, the stop sequence.
    public var recordSubID: LSID?
    public var fieldValue: String?

    public init() {}

    public static let fileName = "translations.txt"
    public static let columns: [FeedColumn<Self>] = [
        .init("table_name", \.tableName, .key),
        .init("field_name", \.fieldName, .key),
        .init("language", \.language, .key),
        .init("translation", \.translation, .required),
        .init("record_id", \.recordID),
        .init("record_sub_id", \.recordSubID),
        .init("field_value", \.fieldValue),
    ]
}
