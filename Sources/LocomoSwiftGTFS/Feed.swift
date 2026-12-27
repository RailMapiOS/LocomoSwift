// The Swift Programming Language
// https://docs.swift.org/swift-book
//
//  LocomoSwift.swift
//
//  Created by Jérémie Patot on 20/09/2024.
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import ZIPFoundation

/// - Tag: LSID
public typealias LSID = String

/// - Tag: LSError
public enum LSError: Error {
    case emptySubstring
    case commaExpected
    case quoteExpected
    case invalidFieldType
    case missingRequiredFields
    case headerRecordMismatch
    case invalidColor
    case invalidURL
    case downloadFailed
    case fileNotFound
    case extractionFailed
}

extension LSError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .emptySubstring:
            return "Substring is empty"
        case .commaExpected:
            return "A comma was expected, but not found"
        case .quoteExpected:
            return "A quote was expected, but not found"
        case .invalidFieldType:
            return "An invalid field type was found"
        case .missingRequiredFields:
            return "One or more required fields is missing"
        case .headerRecordMismatch:
            return "The number of header and data fields are not the same"
        case .invalidColor:
            return "An invalid color was found"
        case .invalidURL:
            return "The URL is invalid."
        case .downloadFailed:
            return "File download failed."
        case .fileNotFound:
            return "Temporary file not found."
        case .extractionFailed:
            return "ZIP archive extraction failed."
        }
    }
}

/// - Tag: LSAssignError
public enum LSAssignError: Error {
    case invalidPath
    case invalidValue
}

extension LSAssignError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidPath:
            return "Path is invalid"
        case .invalidValue:
            return "Could not value convert to target type"
        }
    }
}

/// - Tag: LSSomethingError
public enum LSSomethingError: Error {
    case noDataRecordsFound
}

/// A struct representing a feed of transit data.
///
/// A `Feed` contains various types of data related to agencies, routes, stops, trips, and more.
/// - Tag: Feed
public struct Feed: Identifiable, Sendable {
    /// A unique identifier for the feed.
    public let id: UUID
    /// Agencies associated with the feed.
    public var agencies: Agencies?
    /// Routes associated with the feed.
    public var routes: Routes?
    /// Stops associated with the feed.
    public var stops: Stops?
    /// Trips associated with the feed.
    public var trips: Trips?
    /// Stop times associated with the feed.
    public var stopTimes: StopTimes?
    /// Calendar dates associated with the feed.
    public var calendarDates: CalendarDates?
    /// Weekly service patterns from `calendar.txt`. A feed defines its services
    /// here, in ``calendarDates``, or in both.
    public var serviceCalendars: ServiceCalendars?
    /// Shapes associated with the feed (optional in GTFS).
    public var shapes: Shapes?

    /// What was missing or unreadable when the feed was loaded, file by file.
    ///
    /// Empty for a complete, valid feed, and for a feed created in code.
    public internal(set) var issues: [FeedIssue] = []

    /// How to deal with the problems found in a feed.
    public enum LoadingMode: Hashable, Sendable {
        /// Keeps everything that can be read, and lists the rest in
        /// ``Feed/issues``. Fails only if nothing usable is found.
        case lenient
        /// Fails at the first missing required file, malformed row, missing
        /// identifier or invalid value. An unreadable time, location type or
        /// accessibility is the exception, as is the absence of a column other
        /// than the identifiers: it is read as `nil`, and listed in
        /// ``Feed/issues``.
        case strict
    }

    /// The first agency found in the feed, if any.
    public var agency: Agency? {
        return agencies?.first
    }

    /// Loads a GTFS feed from a ZIP file or a folder.
    ///
    /// Files are read and parsed at the same time. By default, missing files and
    /// damaged rows do not make loading fail: check ``issues`` to know what is
    /// missing.
    ///
    /// ```swift
    /// let feed = try await Feed(contentsOfURL: url)
    /// for issue in feed.issues {
    ///     print(issue) // stops.txt:12: skippedRow (3 times)
    /// }
    /// ```
    ///
    /// Without a usable `agency.txt`, the time zone is unknown and stop times
    /// are expressed in GMT.
    ///
    /// - Parameters:
    ///   - url: A folder or a ZIP file on disk, or the address of a ZIP file.
    ///   - keepFiles: Whether to keep the downloaded file, in the temporary
    ///     directory of the system.
    ///   - mode: Whether to load what can be read, or to fail at the first
    ///     problem.
    ///
    /// - Throws: An error if the feed cannot be downloaded or opened, if it
    ///   contains nothing usable or, in strict mode, at the first problem that
    ///   ``LoadingMode/strict`` does not tolerate.
    public init(contentsOfURL url: URL, keepFiles: Bool = false, mode: LoadingMode = .lenient) async throws {
        guard url.isFileURL else {
            self = try await Self.download(URLRequest(url: url), keepFiles: keepFiles, mode: mode)
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw LSError.fileNotFound
        }
        self = isDirectory.boolValue
            ? try await FeedLoader(container: .folder(url), mode: mode).load()
            : try await Self.unarchive(url, mode: mode)
    }

    private static func unarchive(_ url: URL, mode: LoadingMode) async throws -> Feed {
        do {
            _ = try Archive(url: url, accessMode: .read, pathEncoding: nil)
        } catch {
            throw LSError.extractionFailed
        }
        return try await FeedLoader(container: .archive(url), mode: mode).load()
    }

    static func download(_ request: URLRequest, keepFiles: Bool, mode: LoadingMode) async throws -> Feed {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            if !keepFiles { try? FileManager.default.removeItem(at: folder) }
        }
        let archiveURL = folder.appendingPathComponent("feed.zip")
        let response = try await FeedDownload(request, to: archiveURL).run()
        if let response = response as? HTTPURLResponse, response.statusCode != 200 {
            try? FileManager.default.removeItem(at: folder)
            throw LSError.downloadFailed
        }
        return try await unarchive(archiveURL, mode: mode)
    }

    /// Creates a feed from its parts.
    public init(
        agencies: Agencies? = nil,
        routes: Routes? = nil,
        stops: Stops? = nil,
        trips: Trips? = nil,
        stopTimes: StopTimes? = nil,
        calendarDates: CalendarDates? = nil,
        shapes: Shapes? = nil,
        serviceCalendars: ServiceCalendars? = nil
    ) {
        self.id = UUID()
        self.agencies = agencies
        self.routes = routes
        self.stops = stops
        self.trips = trips
        self.stopTimes = stopTimes
        self.calendarDates = calendarDates
        self.shapes = shapes
        self.serviceCalendars = serviceCalendars
    }

    @available(*, deprecated, renamed: "init(agencies:routes:stops:trips:stopTimes:calendarDates:shapes:serviceCalendars:)")
    public init(
        agencices: Agencies?,
        routes: Routes? = nil,
        stops: Stops? = nil,
        trips: Trips? = nil,
        stopTimes: StopTimes? = nil,
        calendarDates: CalendarDates? = nil,
        shapes: Shapes? = nil,
        serviceCalendars: ServiceCalendars? = nil
    ) throws {
        self.init(
            agencies: agencices, routes: routes, stops: stops, trips: trips, stopTimes: stopTimes,
            calendarDates: calendarDates, shapes: shapes, serviceCalendars: serviceCalendars
        )
    }
}
