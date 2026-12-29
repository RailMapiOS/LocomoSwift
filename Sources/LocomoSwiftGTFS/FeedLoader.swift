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

    /// The names of the files next to `stops.txt` or, failing that, to the first
    /// other file of a feed.
    func fileNames() throws -> [String] {
        switch self {
        case .folder(let url):
            return try FileManager.default.contentsOfDirectory(atPath: url.path)
        case .archive(let url):
            let paths = try Archive(url: url, accessMode: .read)
                .filter { $0.type == .file }
                .map { $0.path.split(separator: "/").map(String.init) }
                .filter { $0.first != "__MACOSX" }
            let feedFile = FeedLoader.mainFiles.lazy.compactMap { name in
                paths.filter { $0.last?.lowercased() == name }.min { $0.count < $1.count }
            }.first
            guard let folder = feedFile?.dropLast() else { return [] }
            return paths.filter { $0.dropLast() == folder }.compactMap(\.last)
        }
    }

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

    static let mainFiles = [
        "stops.txt", "routes.txt", "trips.txt", "stop_times.txt", "agency.txt",
        "calendar.txt", "calendar_dates.txt", "shapes.txt",
    ]

    func load() async throws -> Feed {
        async let agencies = load("agency.txt", isRequired: true) { try Agencies(from: $0, log: &$1) }
        async let routes = load("routes.txt", isRequired: true) { try Routes(from: $0, log: &$1) }
        async let stops = load("stops.txt", isRequired: true) { try Stops(from: $0, log: &$1) }
        async let trips = load("trips.txt", isRequired: true) { try Trips(from: $0, log: &$1) }
        async let stopTimes = load("stop_times.txt", isRequired: true) { try StopTimes(from: $0, log: &$1) }
        async let calendars = load("calendar.txt") { try ServiceCalendars(from: $0, log: &$1) }
        async let calendarDates = load("calendar_dates.txt") { try CalendarDates(from: $0, log: &$1) }
        async let shapes = load("shapes.txt") { try Shapes(from: $0, log: &$1) }

        var feed = Feed()
        if let table = try await agencies.table { feed.agencies = table }
        if let table = try await routes.table { feed.routes = table }
        if let table = try await stops.table { feed.stops = table }
        if let table = try await trips.table { feed.trips = table }
        if let table = try await stopTimes.table { feed.stopTimes = table }
        let weekly = try await calendars.table, exceptions = try await calendarDates.table
        if let weekly { feed.serviceCalendars = weekly }
        if let exceptions { feed.calendarDates = exceptions }
        if let table = try await shapes.table { feed.shapes = table }

        if mode == .strict, feed.agencies.isEmpty {
            var log = FeedIssueLog(file: "agency.txt", mode: mode)
            try log.reject(.missingFile)
        }

        feed.issues = try await agencies.issues
        feed.issues += try await routes.issues
        feed.issues += try await stops.issues
        feed.issues += try await trips.issues
        feed.issues += try await stopTimes.issues
        feed.issues += try await calendars.issues
        feed.issues += try await calendarDates.issues
        feed.issues += try await shapes.issues
        if weekly == nil, exceptions == nil {
            // Either calendar file may be omitted, but not both.
            var log = FeedIssueLog(file: "calendar.txt", mode: mode)
            try log.reject(.missingFile)
            feed.issues += log.issues
        }
        try await loadOptionalFiles(into: &feed)

        // Tolerating a damaged feed is not accepting anything as a feed.
        guard !(feed.agencies.isEmpty && feed.routes.isEmpty && feed.stops.isEmpty
                && feed.trips.isEmpty && feed.stopTimes.isEmpty)
        else { throw LSError.missingRequiredFields }
        return feed
    }

    // MARK: Optional files

    /// A file that few feeds have.
    private struct OptionalFile: Sendable {
        let name: String
        /// Reads the file, and returns how to store its contents.
        let read: @Sendable (Data, inout FeedIssueLog) throws -> @Sendable (inout Feed) -> Void

        init(_ name: String, _ read: @escaping @Sendable (Data, inout FeedIssueLog) throws -> @Sendable (inout Feed) -> Void) {
            self.name = name
            self.read = read
        }

        init<Row: FeedRow>(_ path: any WritableKeyPath<Feed, [Row]> & Sendable) {
            self.init(Row.fileName) { data, log in
                let rows = try Row.rows(from: FeedLoader.text(from: data, &log), log: &log)
                return { $0[keyPath: path] = rows }
            }
        }
    }

    private static let optionalFiles: [OptionalFile] = [
        OptionalFile(FeedInfo.fileName) { data, log in
            let info = try FeedInfo.rows(from: text(from: data, &log), log: &log).first
            return { $0.feedInfo = info }
        },
        OptionalFile(OnDemandZone.fileName) { data, log in
            let zones = try OnDemandZone.zones(from: data, log: &log)
            return { $0.onDemandZones = zones }
        },
        OptionalFile(\.frequencies),
        OptionalFile(\.transfers),
        OptionalFile(\.pathways),
        OptionalFile(\.levels),
        OptionalFile(\.locationGroups),
        OptionalFile(\.locationGroupStops),
        OptionalFile(\.bookingRules),
        OptionalFile(\.notices),
        OptionalFile(\.noticeAssignments),
        OptionalFile(\.tripSegments),
        OptionalFile(\.translations),
        OptionalFile(\.attributions),
        OptionalFile(\.licenses),
        OptionalFile(\.fareAttributes),
        OptionalFile(\.fareRules),
        OptionalFile(\.fareProducts),
        OptionalFile(\.fareMedia),
        OptionalFile(\.riderCategories),
        OptionalFile(\.fareLegRules),
        OptionalFile(\.fareLegJoinRules),
        OptionalFile(\.fareTransferRules),
        OptionalFile(\.timeframes),
        OptionalFile(\.areas),
        OptionalFile(\.areaStops),
        OptionalFile(\.networks),
        OptionalFile(\.networkRoutes),
    ]

    /// Loads the optional files that are there, and lists those that cannot be
    /// read, whether they are new in GTFS or specific to the producer.
    private func loadOptionalFiles(into feed: inout Feed) async throws {
        let names = ((try? container.fileNames()) ?? []).sorted()
        let present = Set(names.map { $0.lowercased() })
        let files = Self.optionalFiles.filter { present.contains($0.name) }

        let loaded = try await withThrowingTaskGroup(
            of: (Int, Loaded<@Sendable (inout Feed) -> Void>).self
        ) { group in
            for (index, file) in files.enumerated() {
                group.addTask { (index, try loadOptionalFile(file)) }
            }
            return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        for index in files.indices {
            loaded[index]?.table?(&feed)
            feed.issues += loaded[index]?.issues ?? []
        }

        let known = Set(Self.mainFiles + Self.optionalFiles.map(\.name))
        for name in names where !known.contains(name.lowercased()) && !name.hasPrefix(".")
            && ["txt", "csv", "geojson"].contains(name.split(separator: ".").last?.lowercased()) {
            var log = FeedIssueLog(file: name, mode: mode)
            log.record(.unsupportedFile)
            feed.issues += log.issues
        }
    }

    private func loadOptionalFile(_ file: OptionalFile) throws -> Loaded<@Sendable (inout Feed) -> Void> {
        var log = FeedIssueLog(file: file.name, mode: mode)
        let data: Data?
        do {
            data = try container.contents(of: file.name)
        } catch {
            try log.reject(.unreadableFile, reason: error)
            return (nil, log.issues)
        }
        guard let data, !data.isEmpty else { return (nil, log.issues) }
        let store = try file.read(data, &log)
        return (store, log.issues)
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
            try log.reject(.unreadableFile, reason: error)
            return (nil, log.issues)
        }
        guard let data else {
            if isRequired { try log.reject(.missingFile) }
            return (nil, log.issues)
        }
        if data.isEmpty, isRequired { log.record(.missingFile) }
        let table = try parse(Self.text(from: data, &log), &log)
        return (table, log.issues)
    }

    /// Decodes a file that should be UTF-8, but may come from an older tool.
    static func text(from data: Data, _ log: inout FeedIssueLog) throws -> String {
        if let text = String(data: data, encoding: .utf8) { return text }
        try log.reject(.invalidEncoding)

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
