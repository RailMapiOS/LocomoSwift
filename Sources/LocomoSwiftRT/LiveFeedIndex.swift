//
//  LiveFeedIndex.swift
//  LocomoSwift
//

import Foundation
import LocomoSwiftGTFS

extension FeedIndex {
    /// Combines the schedule with realtime trip updates.
    ///
    /// ```swift
    /// let index = FeedIndex(feed)
    /// let live = index.applying(try await manager.fetchTripUpdates(from: source))
    /// ```
    ///
    /// Each call starts from the schedule: keep the index, and call this again
    /// with the next updates.
    ///
    /// - Parameters:
    ///   - updates: All the current trip updates of the provider.
    ///   - date: When the updates were published. Many providers do not say which
    ///     day a trip runs: the closest one is chosen.
    public func applying(_ updates: [RealtimeTripUpdate], at date: Date = Date()) -> LiveFeedIndex {
        LiveFeedIndex(self, updates, at: date)
    }
}

/// The schedule of a `FeedIndex`, with the delays and cancellations of
/// realtime trip updates.
///
/// ```swift
/// let today = ServiceDate(.now, in: agency.timeZone)
/// for departure in live.departures(atStop: "S1", on: today) {
///     print(departure.departure ?? "?", departure.departureDelay ?? 0, departure.status)
/// }
/// ```
///
/// A delay also applies to the next stops of the trip, up to the next
/// prediction. Stops that a trip was not scheduled to serve are left out, except
/// for a change of platform, and for trips that were added or replaced.
public struct LiveFeedIndex: Sendable {
    /// The schedule.
    public let index: FeedIndex
    /// The updates that refer to no known trip, or to one that does not run
    /// around the date given.
    ///
    /// If most of them are here, the realtime feed was made for another version
    /// of the schedule.
    public let unmatchedUpdates: [RealtimeTripUpdate]

    private let updates: [TripRun: RealtimeTripUpdate]
    /// The trips that serve a stop they were not scheduled at.
    private let unscheduledTrips: [LSID: Set<TripRun>]
    /// For trips that run at a frequency: the runs that leave at another time
    /// than expected, and the expected ones that they stand for.
    private let extraRuns: [TripRun: [TripRun]]
    private let replacedRuns: Set<TripRun>

    // MARK: Lookups

    /// The departures from a stop, sorted by time, for the trips of a service day.
    ///
    /// They include canceled trips and skipped stops: check
    /// ``LiveStopTime/status``. Trips that end at this stop are left out.
    ///
    /// Trips past midnight belong to the service of the day before: at 1 AM,
    /// look at both days. Stations often have one stop per platform: look at
    /// each of them.
    ///
    /// A trip that runs at a frequency has one departure for each run.
    public func departures(atStop id: LSID, on day: ServiceDate) -> [LiveStopTime] {
        let services = index.activeServices(on: day)
        let scheduled = Set(Set(index.stopTimes(atStop: id).map(\.tripID)).flatMap { runs(ofTrip: $0, on: day) })
        let unscheduled = (unscheduledTrips[id] ?? []).filter { $0.day == day }

        let dayStart = day.start(in: index.timeZone)
        var departures: [LiveStopTime] = []
        for trip in scheduled.union(unscheduled) {
            guard updates[trip] != nil else {
                // Most trips have no update: read only the rows of this stop.
                guard let details = index.trip(trip.tripID), services.contains(details.serviceID) else { continue }
                let rows = index.stopTimes(forTrip: trip.tripID)
                let start = trip.startTime == nil ? dayStart : trip.start(rows, in: index.timeZone)
                for row in rows.dropLast() where row.stopID == id {
                    departures.append(LiveStopTime(row, of: details, trip, startingAt: start))
                }
                continue
            }
            let stops = stopTimes(of: trip, services: services)
            // The last stop that is served, except by a trip that is canceled.
            let end = stops.lastIndex { $0.status == .scheduled || $0.status == .added }
            for (position, stop) in stops.dropLast().enumerated() where stop.stopID == id {
                var stop = stop
                if position == end { stop.status = .canceled }
                departures.append(stop)
            }
        }
        return departures.sorted {
            let (left, right) = ($0.departure ?? .distantFuture, $1.departure ?? .distantFuture)
            return left == right ? $0.tripID < $1.tripID : left < right
        }
    }

    /// The stops of a trip, in travel order, or an empty array if the trip does
    /// not run that day.
    ///
    /// For a trip that runs at a frequency, `startTime` tells which run to choose:
    /// see ``LiveStopTime/ID-swift.struct/startTime``. By default, it is the first
    /// one of the day.
    public func stopTimes(forTrip id: LSID, on day: ServiceDate, startingAt startTime: ServiceTime? = nil) -> [LiveStopTime] {
        let runs = runs(ofTrip: id, on: day)
        guard let run = startTime == nil ? runs.first : runs.first(where: { $0.startTime == startTime }) else { return [] }
        return stopTimes(of: run, services: index.activeServices(on: day))
    }

    /// The runs of a trip, sorted by time, whether its service is active or not.
    private func runs(ofTrip id: LSID, on day: ServiceDate) -> [TripRun] {
        let expected = index.runs(ofTrip: id, on: day)
        guard let extra = extraRuns[TripRun(tripID: id, day: day)] else { return expected }
        return (expected.filter { !replacedRuns.contains($0) } + extra)
            .sorted { ($0.startTime?.seconds ?? 0) < ($1.startTime?.seconds ?? 0) }
    }

    private func stopTimes(of key: TripRun, services: Set<LSID>) -> [LiveStopTime] {
        let update = updates[key], trip = index.trip(key.tripID)
        if let update {
            if update.trip.scheduleRelationship == .deleted { return [] }
            if update.replacesSchedule(of: trip) { return Self.ownStopTimes(of: update, key, trip) }
        } else {
            guard let trip, services.contains(trip.serviceID) else { return [] }
        }

        let rows = index.stopTimes(forTrip: key.tripID)
        let matches = Self.match(update?.stopTimeUpdates ?? [], to: rows)
        let start = key.start(rows, in: index.timeZone)
        let isCanceled = update?.trip.scheduleRelationship == .canceled
        // The delay of the trip applies until a stop has its own.
        var delay = update?.delay.map(TimeInterval.init)

        func estimate(_ event: RealtimeStopTimeEvent?, _ scheduled: Date?) -> Date? {
            // A time takes precedence over a delay.
            if let time = event?.knownTime, event?.hasReliableTime(scheduled) != false {
                if let scheduled { delay = time.timeIntervalSince(scheduled) }
                return time
            }
            if let own = event?.delay { delay = TimeInterval(own) }
            guard let scheduled, let delay else { return nil }
            return scheduled.addingTimeInterval(delay)
        }

        return zip(rows, matches).map { row, match in
            var stop = LiveStopTime(row, of: trip, key, startingAt: start, update)
            stop.stopID = match?.servedStopID ?? row.stopID
            switch match?.scheduleRelationship {
            case _ where isCanceled: stop.status = .canceled
            case .skipped: stop.status = .skipped // The delay goes on after this stop.
            case .noData: delay = nil
            default:
                stop.estimatedArrival = estimate(match?.arrival, stop.scheduledArrival)
                stop.estimatedDeparture = estimate(match?.departure, stop.scheduledDeparture)
            }
            return stop
        }
    }

    /// The stops of a trip that does not follow the schedule.
    private static func ownStopTimes(of update: RealtimeTripUpdate, _ key: TripRun, _ trip: Trip?) -> [LiveStopTime] {
        let isReplacement = update.trip.scheduleRelationship == .replacement
        return update.stopTimeUpdates.enumerated().compactMap { position, stop in
            guard let stopID = stop.servedStopID else { return nil }
            let arrival = stop.arrival ?? stop.departure, departure = stop.departure ?? stop.arrival
            let isSkipped = stop.scheduleRelationship == .skipped
            return LiveStopTime(
                id: .init(
                    tripID: key.tripID, day: key.day, startTime: key.startTime,
                    stopSequenceNumber: stop.stopSequence.map(UInt.init) ?? UInt(position)
                ),
                stopID: stopID, status: isSkipped ? .skipped : isReplacement ? .scheduled : .added,
                trip: trip, stopTime: nil, frequency: key.frequency,
                scheduledArrival: arrival?.ownScheduledTime, scheduledDeparture: departure?.ownScheduledTime,
                estimatedArrival: isSkipped ? nil : arrival?.knownTime,
                estimatedDeparture: isSkipped ? nil : departure?.knownTime, update: update
            )
        }
    }

    // MARK: Building

    fileprivate init(_ index: FeedIndex, _ updates: [RealtimeTripUpdate], at date: Date) {
        var finder = TripFinder(index, updates, at: date)
        var byTrip: [TripRun: RealtimeTripUpdate] = [:]
        var unscheduled: [LSID: Set<TripRun>] = [:]
        var extra: [TripRun: [TripRun]] = [:]
        var unmatched: [RealtimeTripUpdate] = []

        for update in updates {
            let tripID = update.ownTripID ?? finder.tripID(of: update)
            let trip = tripID.flatMap(index.trip)
            let rows = tripID.map(index.stopTimes(forTrip:)) ?? []
            let matches = Self.match(update.stopTimeUpdates, to: rows)
            let isOwn = update.replacesSchedule(of: trip)
            guard let tripID, trip != nil || isOwn,
                  let key = finder.run(of: update, tripID, trip, rows, matches)
            else {
                unmatched.append(update)
                continue
            }
            if key.startTime != nil, byTrip[key] == nil, !index.runs(ofTrip: tripID, on: key.day).contains(key) {
                extra[TripRun(tripID: tripID, day: key.day), default: []].append(key)
            }
            byTrip[key] = update
            if isOwn {
                for stop in update.stopTimeUpdates { stop.servedStopID.map { _ = unscheduled[$0, default: []].insert(key) } }
            } else {
                for (row, match) in zip(rows, matches) {
                    if let stopID = match?.servedStopID, stopID != row.stopID { unscheduled[stopID, default: []].insert(key) }
                }
            }
        }
        self.index = index
        self.updates = byTrip
        unscheduledTrips = unscheduled
        extraRuns = extra
        replacedRuns = Self.runs(replacedBy: extra, in: index, except: byTrip)
        unmatchedUpdates = unmatched
    }

    /// The expected runs that the extra ones stand for: the closest ones, if no
    /// other update is about them.
    ///
    /// Vehicles that run at a frequency do not leave at exact times, so they are
    /// rarely where the schedule would have them.
    private static func runs(
        replacedBy extra: [TripRun: [TripRun]], in index: FeedIndex, except updates: [TripRun: RealtimeTripUpdate]
    ) -> Set<TripRun> {
        var replaced = Set<TripRun>()
        for (trip, runs) in extra {
            let expected = index.runs(ofTrip: trip.tripID, on: trip.day).filter { updates[$0] == nil }
            for run in runs {
                func distance(_ other: TripRun) -> Int { abs((other.startTime?.seconds ?? 0) - (run.startTime?.seconds ?? 0)) }
                let closest = expected.filter { !replaced.contains($0) }.min { distance($0) < distance($1) }
                if let closest, distance(closest) * 2 <= closest.frequency?.headway ?? 0 { replaced.insert(closest) }
            }
        }
        return replaced
    }

    /// Finds the update of each row of a trip.
    private static func match(_ updates: [RealtimeStopTimeUpdate], to rows: [StopTime]) -> [RealtimeStopTimeUpdate?] {
        var matches = [RealtimeStopTimeUpdate?](repeating: nil, count: rows.count)
        var next = 0
        for update in updates {
            let numbered = update.stopSequence.flatMap { number in
                rows.firstIndex { $0.stopSequenceNumber == UInt(number) }
            }
            var found = numbered
            if let stopID = update.stopID, numbered.map({ rows[$0].stopID != stopID }) ?? true {
                // Some providers number stops differently in both feeds. If the
                // trip never stops there, this is a change of platform.
                found = rows[next...].firstIndex { $0.stopID == stopID }
                if found == nil, !rows.contains(where: { $0.stopID == stopID }) { found = numbered }
            }
            guard let found else { continue }
            matches[found] = update
            next = found + 1
        }
        return matches
    }
}

extension FeedIndex {
    /// The scheduled runs of a trip, sorted by time: one, unless it runs at a
    /// frequency.
    fileprivate func runs(ofTrip id: LSID, on day: ServiceDate) -> [TripRun] {
        let frequencies = frequencies(forTrip: id)
        guard !frequencies.isEmpty else { return [TripRun(tripID: id, day: day)] }
        return frequencies.flatMap { frequency in
            frequency.startTimes.map { TripRun(tripID: id, day: day, startTime: $0, frequency: frequency) }
        }
    }
}

// MARK: - TripFinder

/// Finds which trip, on which day, an update is about.
private struct TripFinder {
    private let index: FeedIndex
    private let date: Date
    private var services: [ServiceDate: Set<LSID>] = [:]

    /// How GTFS Realtime describes a trip without its identifier.
    private struct Start: Hashable {
        let routeID: LSID
        let direction: UInt?
        let time: ServiceTime
        let day: ServiceDate

        init?(_ trip: RealtimeTripDescriptor) {
            guard let routeID = trip.routeID, let time = trip.startTime.flatMap(ServiceTime.init),
                  let day = trip.startDate.flatMap(ServiceDate.init)
            else { return nil }
            self.init(routeID: routeID, direction: trip.directionID.map(UInt.init), time: time, day: day)
        }

        init(routeID: LSID, direction: UInt?, time: ServiceTime, day: ServiceDate) {
            self.routeID = routeID
            self.direction = direction
            self.time = time
            self.day = day
        }
    }

    /// The trips for each start. There is no telling which one is meant if there
    /// are several.
    private var tripsByStart: [Start: [LSID]] = [:]

    init(_ index: FeedIndex, _ updates: [RealtimeTripUpdate], at date: Date) {
        self.index = index
        self.date = date
        let starts = Set(updates.filter { $0.ownTripID == nil }.compactMap { Start($0.trip) })
        guard !starts.isEmpty else { return }
        let routes = Set(starts.map(\.routeID)), days = Set(starts.map(\.day))
        for trip in index.trips.values where routes.contains(trip.routeID) {
            let activeDays = days.filter { isActive(trip, on: $0) }
            guard !activeDays.isEmpty else { continue }
            let frequencies = index.frequencies(forTrip: trip.tripID)
            let times = frequencies.isEmpty
                ? [index.stopTimes(forTrip: trip.tripID).first?.departure].compactMap(\.self)
                : frequencies.flatMap(\.startTimes)
            for day in activeDays {
                // The update may not give the direction.
                for direction in Set([trip.direction?.rawValue, nil]) {
                    for time in times {
                        let start = Start(routeID: trip.routeID, direction: direction, time: time, day: day)
                        if starts.contains(start) { tripsByStart[start, default: []].append(trip.tripID) }
                    }
                }
            }
        }
    }

    private mutating func isActive(_ trip: Trip, on day: ServiceDate) -> Bool {
        if let known = services[day] { return known.contains(trip.serviceID) }
        let active = index.activeServices(on: day)
        services[day] = active
        return active.contains(trip.serviceID)
    }

    func tripID(of update: RealtimeTripUpdate) -> LSID? {
        // Without an identifier of its own, a duplicate would replace the original.
        guard update.trip.scheduleRelationship != .duplicated,
              let trips = Start(update.trip).flatMap({ tripsByStart[$0] }), trips.count == 1
        else { return nil }
        return trips[0]
    }

    /// The run of a trip that the update is about.
    mutating func run(
        of update: RealtimeTripUpdate, _ tripID: LSID, _ trip: Trip?, _ rows: [StopTime], _ matches: [RealtimeStopTimeUpdate?]
    ) -> TripRun? {
        let frequencies = index.frequencies(forTrip: tripID)
        guard let trip, !frequencies.isEmpty else {
            return day(of: update, trip, rows, matches).map { TripRun(tripID: tripID, day: $0) }
        }
        let startTime = update.trip.startTime.flatMap(ServiceTime.init)
        let startDate = update.trip.startDate.flatMap(ServiceDate.init)
        func run(_ day: ServiceDate, _ time: ServiceTime) -> TripRun {
            let frequency = frequencies.last { $0.startTime <= time } ?? frequencies[0]
            return TripRun(tripID: tripID, day: day, startTime: time, frequency: frequency)
        }
        if let startDate, let startTime { return run(startDate, startTime) }

        // Without the time or the day, take the run closest to a prediction or,
        // if only the day is missing, to now.
        guard let first = rows.first?.departure ?? rows.first?.arrival else { return nil }
        var reference = (time: date, offset: 0), hasPrediction = false
        for (row, match) in zip(rows, matches) where match?.scheduleRelationship != .skipped {
            guard let time = (match?.departure ?? match?.arrival)?.knownTime, let scheduled = row.departure ?? row.arrival
            else { continue }
            reference = (time, scheduled.seconds - first.seconds)
            hasPrediction = true
            break
        }
        guard hasPrediction || startTime != nil else { return nil }
        let times = startTime.map { [$0] } ?? frequencies.flatMap(\.startTimes)
        let today = ServiceDate(reference.time, in: index.timeZone)
        let days = startDate.map { [$0] } ?? (-2...1).map(today.advanced(by:)).filter { isActive(trip, on: $0) }
        let candidates = days.flatMap { day in
            let start = day.start(in: index.timeZone).addingTimeInterval(TimeInterval(reference.offset))
            return times.map { (run(day, $0), abs(start.addingTimeInterval(TimeInterval($0.seconds)).timeIntervalSince(reference.time))) }
        }
        return candidates.min { $0.1 < $1.1 }?.0
    }

    /// The service day of the trip.
    private mutating func day(
        of update: RealtimeTripUpdate, _ trip: Trip?, _ rows: [StopTime], _ matches: [RealtimeStopTimeUpdate?]
    ) -> ServiceDate? {
        let text = update.trip.scheduleRelationship == .duplicated ? update.tripProperties?.startDate : nil
        if let day = (text ?? update.trip.startDate).flatMap(ServiceDate.init) { return day }

        guard let trip, let first = rows.first(where: { $0.departure ?? $0.arrival != nil }),
              let last = rows.last(where: { $0.departure ?? $0.arrival != nil }),
              let start = first.departure ?? first.arrival, let end = last.departure ?? last.arrival
        else {
            let time = update.stopTimeUpdates.lazy.compactMap { ($0.departure ?? $0.arrival)?.knownTime }.first
            return time.map { ServiceDate($0, in: index.timeZone) }
        }

        // A prediction for a known stop tells the day. Otherwise, take the day
        // when the trip runs the closest to now.
        var reference = (time: date, range: start...max(start, end))
        var hasPrediction = false
        for (row, match) in zip(rows, matches) where match?.scheduleRelationship != .skipped {
            guard let time = (match?.departure ?? match?.arrival)?.knownTime, let scheduled = row.departure ?? row.arrival
            else { continue }
            reference = (time, scheduled...scheduled)
            hasPrediction = true
            break
        }
        let today = ServiceDate(reference.time, in: index.timeZone)
        let days = (-(reference.range.upperBound.hour / 24) - 1...1).map(today.advanced(by:))
        func distance(_ day: ServiceDate) -> TimeInterval {
            let seconds = reference.time.timeIntervalSince(day.start(in: index.timeZone))
            return max(TimeInterval(reference.range.lowerBound.seconds) - seconds, seconds - TimeInterval(reference.range.upperBound.seconds), 0)
        }
        func closest(_ days: [ServiceDate]) -> ServiceDate? { days.min { distance($0) < distance($1) } }

        let active = closest(days.filter { isActive(trip, on: $0) })
        // With a prediction, the trip runs whatever the calendar says.
        if hasPrediction, active.map(distance) ?? .infinity > 43_200 { return closest(days) }
        return active
    }
}

// MARK: - Reading updates

extension RealtimeTripUpdate {
    /// The identifier of the trip, which is a new one for a duplicate.
    fileprivate var ownTripID: LSID? {
        trip.scheduleRelationship == .duplicated ? tripProperties?.tripID : trip.tripID
    }

    /// Whether the stops of the trip are those of the update.
    fileprivate func replacesSchedule(of trip: Trip?) -> Bool {
        switch self.trip.scheduleRelationship {
        case .new, .duplicated, .replacement: true
        case .added: trip == nil
        default: false
        }
    }
}

extension RealtimeStopTimeUpdate {
    fileprivate var servedStopID: LSID? { stopTimeProperties?.assignedStopID ?? stopID }
}

extension RealtimeStopTimeEvent {
    /// Some providers send 0 when they do not know the time.
    fileprivate var knownTime: Date? {
        time.flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
    }

    /// Whether the time is a prediction, rather than something else that the
    /// delay contradicts: some providers send the scheduled time, or that of the
    /// last known position of the vehicle.
    fileprivate func hasReliableTime(_ scheduled: Date?) -> Bool {
        guard let delay, let scheduled, let time = knownTime else { return true }
        let ownDelay = time.timeIntervalSince(scheduled)
        if ownDelay == 0 { return delay == 0 }
        return abs(ownDelay - TimeInterval(delay)) < 1_800
    }

    /// The scheduled time of a trip that is not in the schedule.
    fileprivate var ownScheduledTime: Date? {
        scheduledTime ?? delay.flatMap { delay in knownTime?.addingTimeInterval(-TimeInterval(delay)) }
    }
}
