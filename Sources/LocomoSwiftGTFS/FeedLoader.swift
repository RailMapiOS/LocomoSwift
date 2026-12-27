//
//  FeedLoader.swift
//  LocomoSwift
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import ZIPFoundation

/// Where the files of a feed are read from.
enum FeedContainer: Sendable {
    case folder(URL)
    case archive(URL)

    /// Returns the bytes of a GTFS file, or `nil` if there is no such file.
    func contents(of fileName: String) throws -> Data? {
        switch self {
        case .folder(let url):
            let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
            guard let name = names.first(where: { $0 == fileName })
                    ?? names.first(where: { $0.lowercased() == fileName })
            else { return nil }
            return try Data(contentsOf: url.appendingPathComponent(name))
        case .archive(let url):
            // An `Archive` cannot be shared between tasks. Opening one is cheap.
            let archive = try Archive(url: url, accessMode: .read)
            guard let entry = Self.entry(named: fileName, in: archive) else { return nil }
            var data = Data()
            data.reserveCapacity(Int(min(entry.uncompressedSize, 1 << 28)))
            let checksum = try archive.extract(entry, bufferSize: 1 << 18) { data.append($0) }
            guard checksum == entry.checksum else { throw LSError.extractionFailed }
            return data
        }
    }

    /// Finds a file at the root of an archive or, failing that, in a folder.
    private static func entry(named fileName: String, in archive: Archive) -> Entry? {
        var best: (entry: Entry, depth: Int)?
        for entry in archive where entry.type == .file {
            let path = entry.path.split(separator: "/")
            guard path.last?.lowercased() == fileName, path.first != "__MACOSX" else { continue }
            if best.map({ path.count < $0.depth }) ?? true { best = (entry, path.count) }
        }
        return best?.entry
    }
}

/// Reads and parses the files of a feed, all at the same time.
struct FeedLoader: Sendable {
    let container: FeedContainer
    let mode: Feed.LoadingMode

    typealias Loaded<Table> = (table: Table?, issues: [FeedIssue])

    func load() async throws -> Feed {
        // Times depend on the time zone of the agency.
        let agencies = try load("agency.txt", isRequired: true) { try Agencies(from: $0, log: &$1) }
        guard let timeZone = agencies.table?.first?.timeZone ?? (mode == .lenient ? TimeZone(secondsFromGMT: 0) : nil) else {
            throw LSError.missingRequiredFields
        }

        async let routes = load("routes.txt", isRequired: true) { try Routes(from: $0, log: &$1) }
        async let stops = load("stops.txt", isRequired: true) { try Stops(from: $0, log: &$1) }
        async let trips = load("trips.txt", isRequired: true) { try Trips(from: $0, log: &$1) }
        async let stopTimes = load("stop_times.txt", isRequired: true) {
            try StopTimes(from: $0, timeZone: timeZone, log: &$1)
        }
        async let calendars = load("calendar.txt") { try ServiceCalendars(from: $0, log: &$1) }
        async let calendarDates = load("calendar_dates.txt") { try CalendarDates(from: $0, log: &$1) }
        async let shapes = load("shapes.txt") { try Shapes(from: $0, log: &$1) }

        var feed = Feed()
        feed.agencies = agencies.table
        feed.routes = try await routes.table
        feed.stops = try await stops.table
        feed.trips = try await trips.table
        feed.stopTimes = try await stopTimes.table
        feed.serviceCalendars = try await calendars.table
        feed.calendarDates = try await calendarDates.table
        feed.shapes = try await shapes.table

        feed.issues = agencies.issues
        feed.issues += try await routes.issues
        feed.issues += try await stops.issues
        feed.issues += try await trips.issues
        feed.issues += try await stopTimes.issues
        feed.issues += try await calendars.issues
        feed.issues += try await calendarDates.issues
        feed.issues += try await shapes.issues
        if feed.serviceCalendars == nil, feed.calendarDates == nil {
            // Either calendar file may be omitted, but not both.
            var log = FeedIssueLog(file: "calendar.txt", mode: mode)
            try log.reject(.missingFile, error: LSError.fileNotFound)
            feed.issues += log.issues
        }

        // Tolerating a damaged feed is not accepting anything as a feed.
        let rowCounts = [
            feed.agencies?.agencies.count, feed.routes?.routes.count, feed.stops?.stops.count,
            feed.trips?.trips.count, feed.stopTimes?.stopTimes.count,
        ]
        guard rowCounts.contains(where: { $0 ?? 0 > 0 }) else { throw LSError.missingRequiredFields }
        return feed
    }

    private func load<Table>(
        _ fileName: String,
        isRequired: Bool = false,
        parse: (String, inout FeedIssueLog) throws -> Table
    ) throws -> Loaded<Table> {
        var log = FeedIssueLog(file: fileName, mode: mode)
        let data: Data?
        do {
            data = try container.contents(of: fileName)
        } catch {
            try log.reject(.unreadableFile, error: error)
            return (nil, log.issues)
        }
        guard let data else {
            if isRequired { try log.reject(.missingFile, error: LSError.fileNotFound) }
            return (nil, log.issues)
        }
        if data.isEmpty, isRequired { log.record(.missingFile) }
        let table = try parse(Self.text(from: data, &log), &log)
        return (table, log.issues)
    }

    /// Decodes a file that should be UTF-8, but may come from an older tool.
    static func text(from data: Data, _ log: inout FeedIssueLog) throws -> String {
        if let text = String(data: data, encoding: .utf8) { return text }
        try log.reject(.invalidEncoding, error: LSError.invalidFieldType)

        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) {
            return text
        }
        // A few broken bytes in a UTF-8 file, or another encoding altogether?
        let repaired = String(decoding: data, as: UTF8.self)
        let isMostlyUTF8 = repaired.unicodeScalars.contains { !$0.isASCII && $0 != "\u{FFFD}" }
        if isMostlyUTF8 { return repaired }
        return String(data: data, encoding: .windowsCP1252)
            ?? String(data: data, encoding: .isoLatin1)
            ?? repaired
    }
}
