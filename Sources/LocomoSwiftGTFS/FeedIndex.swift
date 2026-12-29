//
//  FeedIndex.swift
//  LocomoSwift
//

import Foundation

/// Fast lookups and joins between the collections of a ``Feed``.
///
/// Filtering ``StopTimes`` for each trip reads the whole collection every time.
/// An index reads it once, then answers each lookup directly:
///
/// ```swift
/// let index = FeedIndex(feed)
/// for stopTime in index.stopTimes(forTrip: "T42") {
///     print(index.stop(stopTime.stopID)?.name ?? "?")
/// }
/// ```
///
/// The index is a snapshot: create a new one after changing the feed.
public struct FeedIndex: Sendable {
    private let routes: [LSID: Route]
    private let stops: [LSID: Stop]
    package let trips: [LSID: Trip]
    private let stopTimes: [StopTime]
    private let shapePoints: [ShapePoint]
    private let serviceCalendars: ServiceCalendars
    private let calendarDates: CalendarDates
    private let frequencies: [LSID: [Frequency]]
    /// The time zone of stop times. All the agencies of a feed share it.
    package let timeZone: TimeZone

    // Producers usually keep the rows of a trip or a shape together, so runs of
    // rows are far more compact than row numbers.
    private let stopTimesByTrip: [LSID: [Range<Int>]]
    private let stopTimesByStop: [LSID: [Range<Int>]]
    private let pointsByShape: [LSID: [Range<Int>]]

    public init(_ feed: Feed) {
        routes = Self.firstByID(feed.routes.routes, \.routeID)
        stops = Self.firstByID(feed.stops.stops, \.stopID)
        trips = Self.firstByID(feed.trips.trips, \.tripID)
        stopTimes = feed.stopTimes.stopTimes
        shapePoints = feed.shapes.points
        serviceCalendars = feed.serviceCalendars
        calendarDates = feed.calendarDates
        frequencies = Dictionary(grouping: feed.frequencies, by: \.tripID)
            .mapValues { $0.sorted { $0.startTime < $1.startTime } }
        timeZone = feed.agency?.timeZone ?? TimeZone(secondsFromGMT: 0)!
        stopTimesByTrip = Self.runs(in: stopTimes, \.tripID)
        stopTimesByStop = Self.runs(in: stopTimes, \.stopID)
        pointsByShape = Self.runs(in: shapePoints, \.shapeID)
    }

    public func route(_ id: LSID) -> Route? { routes[id] }
    public func stop(_ id: LSID) -> Stop? { stops[id] }
    public func trip(_ id: LSID) -> Trip? { trips[id] }

    /// The stop times of a trip, in travel order.
    ///
    /// If the trip has ``frequencies(forTrip:)``, they are only a model of its
    /// runs.
    public func stopTimes(forTrip id: LSID) -> [StopTime] {
        Self.rows(stopTimesByTrip[id], of: stopTimes).sorted { $0.stopSequenceNumber < $1.stopSequenceNumber }
    }

    /// The periods when a trip runs again and again, sorted by time. Empty for
    /// most trips, which run once a day.
    public func frequencies(forTrip id: LSID) -> [Frequency] { frequencies[id] ?? [] }

    /// Every stop time at a stop, whatever the day, in feed order.
    ///
    /// Stations often have a parent stop and one stop per platform: stop times
    /// refer to the platforms.
    public func stopTimes(atStop id: LSID) -> [StopTime] {
        Self.rows(stopTimesByStop[id], of: stopTimes)
    }

    /// The points of a shape, in travel order.
    public func points(forShape id: LSID) -> [ShapePoint] {
        Self.rows(pointsByShape[id], of: shapePoints).sorted { $0.sequence < $1.sequence }
    }

    /// The services that run on a day. See ``Feed/activeServices(on:)``.
    package func activeServices(on day: ServiceDate) -> Set<LSID> {
        Feed(calendarDates: calendarDates, serviceCalendars: serviceCalendars).activeServices(on: day)
    }

    // MARK: Building

    private static func firstByID<Row>(_ rows: [Row], _ id: (Row) -> LSID) -> [LSID: Row] {
        Dictionary(rows.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
    }

    private static func runs<Row>(in rows: [Row], _ id: (Row) -> LSID) -> [LSID: [Range<Int>]] {
        guard let first = rows.first else { return [:] }
        var runs: [LSID: [Range<Int>]] = [:]
        var start = 0
        var current = id(first)
        for index in rows.indices.dropFirst() {
            let next = id(rows[index])
            guard next != current else { continue }
            runs[current, default: []].append(start..<index)
            start = index
            current = next
        }
        runs[current, default: []].append(start..<rows.count)
        return runs
    }

    private static func rows<Row>(_ runs: [Range<Int>]?, of rows: [Row]) -> [Row] {
        (runs ?? []).flatMap { rows[$0] }
    }
}
