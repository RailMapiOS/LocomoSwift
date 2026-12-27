//
//  LiveFeedIndexTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import LocomoSwift

@Suite("Live Feed Index")
struct LiveFeedIndexTests {

    private let paris = TimeZone(identifier: "Europe/Paris")!
    /// A Monday. The trips run from Monday to Friday, except `SAT`.
    private let monday = ServiceDate("20260105")!

    private func makeIndex() throws -> FeedIndex {
        FeedIndex(Feed(
            agencies: try Agencies(from: "agency_name,agency_url,agency_timezone\nA,https://a.fr,Europe/Paris"),
            trips: try Trips(from: """
            trip_id,route_id,service_id,direction_id
            DAY,R1,WEEK,0
            NEXT,R1,WEEK,0
            NIGHT,R2,WEEK,0
            LOOP,R3,WEEK,1
            TWIN1,R4,WEEK,0
            TWIN2,R4,WEEK,0
            SAT,R1,SAT,0
            """),
            stopTimes: try StopTimes(from: """
            trip_id,arrival_time,departure_time,stop_id,stop_sequence
            DAY,08:00:00,08:00:00,A,1
            DAY,08:10:00,08:12:00,B,2
            DAY,08:20:00,08:20:00,C,3
            DAY,08:30:00,08:30:00,D,4
            NEXT,09:00:00,09:00:00,A,1
            NEXT,09:10:00,09:10:00,B,2
            NIGHT,23:50:00,23:50:00,A,1
            NIGHT,24:10:00,24:10:00,B,2
            NIGHT,24:30:00,24:30:00,C,3
            LOOP,10:00:00,10:00:00,A,10
            LOOP,10:10:00,10:10:00,E,20
            LOOP,10:20:00,10:20:00,A,30
            LOOP,10:30:00,10:30:00,F,40
            TWIN1,11:00:00,11:00:00,G,1
            TWIN1,11:10:00,11:10:00,H,2
            TWIN2,11:00:00,11:00:00,G,1
            TWIN2,11:10:00,11:10:00,H,2
            SAT,08:00:00,08:00:00,A,1
            SAT,08:10:00,08:10:00,B,2
            """),
            serviceCalendars: try ServiceCalendars(from: """
            service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
            WEEK,1,1,1,1,1,0,0,20260101,20260131
            SAT,0,0,0,0,0,1,0,20260101,20260131
            """)
        ))
    }

    private func date(_ time: String, on day: ServiceDate? = nil) -> Date {
        ServiceTime(time)!.date(on: day ?? monday, in: paris)
    }

    private func event(_ time: String? = nil, delay: Int32? = nil) -> RealtimeStopTimeEvent {
        RealtimeStopTimeEvent(delay: delay, time: time.map { date($0) })
    }

    private func update(
        _ tripID: String?, is relationship: TripScheduleRelationship? = nil, day: String? = "20260105",
        delay: Int32? = nil, properties: RealtimeTripProperties? = nil, stops: RealtimeStopTimeUpdate...
    ) -> RealtimeTripUpdate {
        RealtimeTripUpdate(
            trip: RealtimeTripDescriptor(tripID: tripID, startDate: day, scheduleRelationship: relationship),
            stopTimeUpdates: stops, delay: delay, tripProperties: properties
        )
    }

    /// The live stops of the trip `DAY` after one update.
    private func day(delay: Int32? = nil, _ stops: RealtimeStopTimeUpdate...) throws -> [LiveStopTime] {
        let update = RealtimeTripUpdate(
            trip: RealtimeTripDescriptor(tripID: "DAY", startDate: "20260105"), stopTimeUpdates: stops, delay: delay
        )
        return try makeIndex().applying([update]).stopTimes(forTrip: "DAY", on: monday)
    }

    // MARK: Schedule

    @Test("Without updates, departures are those of the schedule")
    func schedule() throws {
        let live = try makeIndex().applying([])
        let departures = live.departures(atStop: "A", on: monday)
        #expect(departures.map(\.tripID) == ["DAY", "NEXT", "LOOP", "LOOP", "NIGHT"])
        #expect(Set(departures.map(\.id)).count == 5)
        #expect(departures[0].departure == date("08:00:00"))
        #expect(departures.allSatisfy { $0.departureDelay == nil && $0.update == nil && $0.status == .scheduled })
        #expect(live.departures(atStop: "D", on: monday).isEmpty, "the trip ends there")

        let saturday = monday.advanced(by: 5)
        #expect(live.departures(atStop: "A", on: saturday).map(\.tripID) == ["SAT"])
        #expect(live.stopTimes(forTrip: "DAY", on: saturday).isEmpty)
        #expect(live.stopTimes(forTrip: "unknown", on: monday).isEmpty)
    }

    // MARK: Delays

    @Test("A delay applies to the next stops, up to the next prediction")
    func propagation() throws {
        let stops = try day(.init(stopID: "B", departure: event(delay: 300)), .init(stopID: "D", arrival: event(delay: 60)))
        #expect(stops.map(\.arrivalDelay) == [nil, nil, 300, 60])
        #expect(stops.map(\.departureDelay) == [nil, 300, 300, 60])
        #expect(stops[2].arrival == date("08:25:00"))
        #expect(stops[2].scheduledArrival == date("08:20:00"))
    }

    @Test("A time gives the delay, and takes precedence over it")
    func times() throws {
        #expect(try day(.init(stopID: "B", arrival: event("08:14:00"))).map(\.departureDelay) == [nil, 240, 240, 240])
        #expect(try day(.init(stopID: "B", arrival: event("08:14:00", delay: 180))).map(\.arrivalDelay) == [nil, 240, 240, 240])
    }

    @Test("A time that contradicts the delay is not a prediction", arguments: ["08:10:00", "07:00:00"])
    func contradictions(time: String) throws {
        let stops = try day(.init(stopID: "B", arrival: event(time, delay: 180)))
        #expect(stops.map(\.arrivalDelay) == [nil, 180, 180, 180])
    }

    @Test("A time of 0 is not a time")
    func zeroTime() throws {
        let event = RealtimeStopTimeEvent(delay: 120, time: Date(timeIntervalSince1970: 0))
        #expect(try day(.init(stopID: "A", departure: event)).map(\.departureDelay) == [120, 120, 120, 120])
    }

    @Test("The delay of the trip applies until a stop has its own")
    func tripDelay() throws {
        #expect(try day(delay: 60).map(\.departureDelay) == [60, 60, 60, 60])
        #expect(try day(delay: 60, .init(stopID: "C", arrival: event(delay: 0))).map(\.departureDelay) == [60, 60, 0, 0])
    }

    @Test("A delay goes on after a skipped stop, but not after a stop without data")
    func skippedAndNoData() throws {
        let skipped = try day(.init(stopID: "A", departure: event(delay: 60)), .init(stopID: "B", scheduleRelationship: .skipped))
        #expect(skipped.map(\.status) == [.scheduled, .skipped, .scheduled, .scheduled])
        #expect(skipped.map(\.departureDelay) == [60, nil, 60, 60])

        let noData = try day(.init(stopID: "A", departure: event(delay: 60)), .init(stopID: "B", scheduleRelationship: .noData))
        #expect(noData.map(\.departureDelay) == [60, nil, nil, nil])
        #expect(noData.allSatisfy { $0.status == .scheduled })
    }

    @Test("Late departures are sorted by their actual time")
    func order() throws {
        let live = try makeIndex().applying([update("DAY", stops: .init(stopID: "A", departure: event(delay: 7200)))])
        #expect(live.departures(atStop: "A", on: monday).map(\.tripID) == ["NEXT", "DAY", "LOOP", "LOOP", "NIGHT"])
    }

    // MARK: Stops

    @Test("Stops are found by number, by identifier, or by both")
    func matching() throws {
        #expect(try day(.init(stopSequence: 3, arrival: event(delay: 60))).map(\.arrivalDelay) == [nil, nil, 60, 60])
        // The numbers of this provider start at 0 instead of 1.
        let shifted = try day(
            .init(stopID: "B", stopSequence: 1, arrival: event(delay: 60)), .init(stopID: "C", stopSequence: 2, arrival: event(delay: 90))
        )
        #expect(shifted.map(\.arrivalDelay) == [nil, 60, 90, 90])
        #expect(shifted.map(\.stopID) == ["A", "B", "C", "D"])
        // A stop that is not on the way is left out.
        #expect(try day(.init(stopID: "Z", arrival: event(delay: 60))).allSatisfy { $0.arrivalDelay == nil })
    }

    @Test("Both passages at the same stop are told apart")
    func loop() throws {
        let live = try makeIndex().applying([update(
            "LOOP", stops: .init(stopID: "A", departure: event(delay: 60)), .init(stopID: "E", departure: event(delay: 120)),
            .init(stopID: "A", departure: event(delay: 180))
        )])
        #expect(live.departures(atStop: "A", on: monday).filter { $0.tripID == "LOOP" }.map(\.departureDelay) == [60, 180])
    }

    @Test("A change of platform moves the departure", arguments: [true, false])
    func platform(isAssigned: Bool) throws {
        let stop = isAssigned
            ? RealtimeStopTimeUpdate(stopID: "B", stopSequence: 2, stopTimeProperties: .init(assignedStopID: "B2"))
            : RealtimeStopTimeUpdate(stopID: "B2", stopSequence: 2)
        let live = try makeIndex().applying([update("DAY", stops: stop)])
        let departure = try #require(live.departures(atStop: "B2", on: monday).first)
        #expect(departure.tripID == "DAY" && departure.stopID == "B2" && departure.stopTime?.stopID == "B")
        #expect(live.departures(atStop: "B", on: monday).map(\.tripID) == ["NIGHT"])
        #expect(live.departures(atStop: "B2", on: monday.advanced(by: 1)).isEmpty)
    }

    // MARK: Cancellations

    @Test("Canceled trips are listed, and deleted ones are not")
    func canceled() throws {
        let live = try makeIndex().applying([update("DAY", is: .canceled, delay: 60), update("NEXT", is: .deleted)])
        let departures = live.departures(atStop: "A", on: monday)
        #expect(departures.map(\.tripID) == ["DAY", "LOOP", "LOOP", "NIGHT"])
        #expect(departures[0].status == .canceled)
        #expect(departures[0].departure == date("08:00:00") && departures[0].departureDelay == nil)
        #expect(live.departures(atStop: "A", on: monday.advanced(by: 1)).first?.status == .scheduled, "only that day")
    }

    @Test("A trip cut short has no departure from its new last stop")
    func cutShort() throws {
        let live = try makeIndex().applying([update(
            "DAY", stops: .init(stopID: "C", scheduleRelationship: .skipped), .init(stopID: "D", scheduleRelationship: .skipped)
        )])
        #expect(live.departures(atStop: "A", on: monday).first?.status == .scheduled)
        #expect(live.departures(atStop: "B", on: monday).first?.status == .canceled)
        #expect(live.departures(atStop: "C", on: monday).first?.status == .skipped)
        #expect(live.stopTimes(forTrip: "DAY", on: monday).map(\.status) == [.scheduled, .scheduled, .skipped, .skipped])
    }

    // MARK: Days

    @Test("Without a day, the closest one is chosen", arguments: [
        ("20260105", "12:00:00", "20260105"),
        ("20260106", "00:20:00", "20260105"), // The trip of Monday is still running.
        ("20260106", "20:00:00", "20260106"),
    ])
    func closestDay(day: String, time: String, expected: String) throws {
        let now = date(time, on: ServiceDate(day))
        let index = try makeIndex()
        let live = index.applying([update("NIGHT", is: .canceled, day: nil)], at: now)
        let days = (0..<3).map(monday.advanced(by:)).filter {
            live.stopTimes(forTrip: "NIGHT", on: $0).first?.status == .canceled
        }
        #expect(days.map(\.description) == [expected])
    }

    @Test("A prediction tells the day, whatever the calendar says")
    func predictedDay() throws {
        let index = try makeIndex(), tuesday = monday.advanced(by: 1)
        let night = update("NIGHT", day: nil, stops: .init(stopID: "B", arrival: event("24:15:00")))
        let live = index.applying([night], at: date("12:00:00", on: tuesday))
        #expect(live.stopTimes(forTrip: "NIGHT", on: monday).map(\.arrivalDelay) == [nil, 300, 300])
        #expect(live.stopTimes(forTrip: "NIGHT", on: tuesday).allSatisfy { $0.update == nil })

        let extra = update("SAT", day: nil, stops: .init(stopID: "A", departure: event("08:02:00")))
        let departures = index.applying([extra], at: date("08:00:00")).departures(atStop: "A", on: monday)
        #expect(departures.first { $0.tripID == "SAT" }?.departureDelay == 120)
    }

    // MARK: Other trips

    @Test("Added trips are listed with their own times")
    func added() throws {
        let trip = update(
            "EXTRA", is: .added, stops: .init(stopID: "A", departure: event("08:35:00", delay: 300)), .init(stopID: "Z", arrival: event("08:50:00"))
        )
        let live = try makeIndex().applying([trip])
        #expect(live.unmatchedUpdates.isEmpty)
        let departure = try #require(live.departures(atStop: "A", on: monday).first { $0.tripID == "EXTRA" })
        #expect(departure.status == .added && departure.trip == nil && departure.stopTime == nil)
        #expect(departure.scheduledDeparture == date("08:30:00") && departure.departureDelay == 300)
        #expect(live.departures(atStop: "Z", on: monday).isEmpty, "the trip ends there")
        #expect(live.stopTimes(forTrip: "EXTRA", on: monday).map(\.stopID) == ["A", "Z"])
    }

    @Test("A duplicate does not change the original trip")
    func duplicated() throws {
        let stops = [RealtimeStopTimeUpdate(stopID: "A", departure: event("08:40:00")), .init(stopID: "B", arrival: event("08:50:00"))]
        let named = update("DAY", is: .duplicated, properties: .init(tripID: "COPY", startDate: "20260105"), stops: stops[0], stops[1])
        let unnamed = update("DAY", is: .duplicated, stops: stops[0], stops[1])
        let live = try makeIndex().applying([named, unnamed])
        #expect(live.departures(atStop: "A", on: monday).prefix(2).map(\.tripID) == ["DAY", "COPY"])
        #expect(live.stopTimes(forTrip: "DAY", on: monday).allSatisfy { $0.update == nil })
        #expect(live.unmatchedUpdates == [unnamed])
    }

    @Test("A replacement has the stops of its update")
    func replacement() throws {
        let live = try makeIndex().applying([update(
            "DAY", is: .replacement, stops: .init(stopID: "A", departure: event("08:05:00")), .init(stopID: "Z", arrival: event("08:30:00"))
        )])
        #expect(live.stopTimes(forTrip: "DAY", on: monday).map(\.stopID) == ["A", "Z"])
        #expect(live.departures(atStop: "B", on: monday).map(\.tripID) == ["NIGHT"])
        #expect(live.departures(atStop: "A", on: monday).first?.trip?.tripID == "DAY")
    }

    @Test("A trip without identifier is found by its route and start, unless there are several")
    func tripsByStart() throws {
        func update(_ route: String, _ start: String, direction: UInt32?) -> RealtimeTripUpdate {
            RealtimeTripUpdate(
                trip: .init(routeID: route, directionID: direction, startTime: start, startDate: "20260105"), delay: 60
            )
        }
        let updates = [
            update("R1", "08:00:00", direction: 0), update("R3", "10:00:00", direction: nil),
            update("R1", "09:00:00", direction: 1), update("R4", "11:00:00", direction: 0),
        ]
        let live = try makeIndex().applying(updates)
        #expect(live.stopTimes(forTrip: "DAY", on: monday).first?.departureDelay == 60)
        #expect(live.stopTimes(forTrip: "LOOP", on: monday).first?.departureDelay == 60)
        #expect(live.unmatchedUpdates == Array(updates.suffix(2)))
    }

    @Test("Updates for unknown trips are set aside")
    func unmatched() throws {
        let unknown = update("OLD", stops: .init(stopID: "A", departure: event(delay: 60)))
        #expect(try makeIndex().applying([unknown]).unmatchedUpdates == [unknown])
    }
}
