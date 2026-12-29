//
//  FrequencyTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import LocomoSwift

@Suite("Frequencies")
struct FrequencyTests {

    private let paris = TimeZone(identifier: "Europe/Paris")!
    private let monday = ServiceDate("20260105")!

    /// `METRO` runs every 10 minutes from 7:00 to 8:00, then every 20 minutes
    /// until 9:00. Its stop times start at 5:00, to check that they are moved.
    /// `BUS` runs once.
    private func makeIndex() throws -> FeedIndex {
        var feed = Feed(
            agencies: try Agencies(from: "agency_name,agency_url,agency_timezone\nA,https://a.fr,Europe/Paris"),
            trips: try Trips(from: "trip_id,route_id,service_id,direction_id\nMETRO,M1,WEEK,0\nBUS,B1,WEEK,0"),
            stopTimes: try StopTimes(from: """
            trip_id,arrival_time,departure_time,stop_id,stop_sequence
            METRO,05:00:00,05:00:00,A,1
            METRO,05:03:00,05:04:00,B,2
            METRO,05:09:00,05:09:00,C,3
            BUS,07:15:00,07:15:00,A,1
            BUS,07:25:00,07:25:00,B,2
            """),
            serviceCalendars: try ServiceCalendars(from: """
            service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
            WEEK,1,1,1,1,1,0,0,20260101,20260131
            """)
        )
        feed.frequencies = try Frequency.rows(from: """
        trip_id,start_time,end_time,headway_secs
        METRO,08:00:00,09:00:00,1200
        METRO,07:00:00,08:00:00,600
        """)
        return FeedIndex(feed)
    }

    private func date(_ time: String) -> Date { ServiceTime(time)!.date(on: monday, in: paris) }

    private func times(_ stops: [LiveStopTime]) -> [String] {
        stops.compactMap { $0.departure }.map {
            ServiceTime(seconds: Int($0.timeIntervalSince(monday.start(in: paris)))).description
        }
    }

    private func metro(
        start: String? = nil, day: String? = "20260105", is relationship: TripScheduleRelationship? = nil,
        trip: String? = "METRO", route: String? = nil, delay: Int32? = nil, _ stops: RealtimeStopTimeUpdate...
    ) -> RealtimeTripUpdate {
        RealtimeTripUpdate(
            trip: RealtimeTripDescriptor(
                tripID: trip, routeID: route, directionID: route == nil ? nil : 0, startTime: start, startDate: day,
                scheduleRelationship: relationship
            ),
            stopTimeUpdates: stops, delay: delay
        )
    }

    // MARK: Schedule

    @Test("The end of the period is not included")
    func startTimes() {
        let frequency = Frequency(
            tripID: "T", startTime: ServiceTime("23:30:00")!, endTime: ServiceTime("24:30:00")!, headway: 1200
        )
        #expect(frequency.startTimes.map(\.description) == ["23:30:00", "23:50:00", "24:10:00"])
        #expect(Frequency(tripID: "T", startTime: frequency.startTime, endTime: frequency.endTime, headway: 0).startTimes.isEmpty)
    }

    @Test("Each run is a departure")
    func departures() throws {
        let live = try makeIndex().applying([])
        let departures = live.departures(atStop: "B", on: monday)
        #expect(times(departures) == [
            "07:04:00", "07:14:00", "07:24:00", "07:34:00", "07:44:00", "07:54:00", "08:04:00", "08:24:00", "08:44:00",
        ])
        #expect(Set(departures.map(\.id)).count == 9)
        #expect(departures.map(\.frequency?.headway) == Array(repeating: 600, count: 6) + Array(repeating: 1200, count: 3))
        #expect(departures[1].id.startTime == ServiceTime("07:10:00"))

        let first = live.departures(atStop: "A", on: monday)
        #expect(first.count == 10, "with the bus")
        #expect(first.filter { $0.tripID == "BUS" }.allSatisfy { $0.frequency == nil && $0.id.startTime == nil })
        #expect(live.departures(atStop: "C", on: monday).isEmpty, "the trip ends there")
        #expect(live.departures(atStop: "A", on: monday.advanced(by: 5)).isEmpty, "no service on Saturday")
    }

    @Test("The stops of a run")
    func stopTimes() throws {
        let live = try makeIndex().applying([])
        #expect(times(live.stopTimes(forTrip: "METRO", on: monday)) == ["07:00:00", "07:04:00", "07:09:00"])
        #expect(times(live.stopTimes(forTrip: "METRO", on: monday, startingAt: ServiceTime("08:20:00"))) == ["08:20:00", "08:24:00", "08:29:00"])
        #expect(live.stopTimes(forTrip: "METRO", on: monday, startingAt: ServiceTime("08:21:00")).isEmpty)
        #expect(times(live.stopTimes(forTrip: "BUS", on: monday)) == ["07:15:00", "07:25:00"])
    }

    // MARK: Realtime

    @Test("An update applies to its run only")
    func update() throws {
        let live = try makeIndex().applying([metro(start: "07:20:00", delay: 120), metro(start: "07:30:00", is: .canceled)])
        #expect(live.unmatchedUpdates.isEmpty)
        let departures = live.departures(atStop: "B", on: monday)
        #expect(times(departures).prefix(4) == ["07:04:00", "07:14:00", "07:26:00", "07:34:00"])
        #expect(departures.map(\.departureDelay) == [nil, nil, 120, nil, nil, nil, nil, nil, nil])
        #expect(departures.map(\.status).filter { $0 == .canceled }.count == 1)
        #expect(departures[3].status == .canceled)
    }

    @Test("A run at another time takes the place of the closest one")
    func otherTime() throws {
        let live = try makeIndex().applying([metro(start: "07:18:00"), metro(start: "09:30:00")])
        #expect(times(live.departures(atStop: "A", on: monday).filter { $0.tripID == "METRO" }) == [
            "07:00:00", "07:10:00", "07:18:00", "07:30:00", "07:40:00", "07:50:00", "08:00:00", "08:20:00", "08:40:00", "09:30:00",
        ])
    }

    @Test("A run at another time does not replace one that has its own update")
    func otherTimeNextToUpdated() throws {
        let live = try makeIndex().applying([metro(start: "07:18:00"), metro(start: "07:20:00", delay: 60)])
        #expect(times(live.departures(atStop: "A", on: monday)).contains("07:18:00"))
        #expect(times(live.departures(atStop: "A", on: monday)).contains("07:21:00"))
    }

    @Test("Without a start time, a prediction tells the run")
    func noStartTime() throws {
        let prediction = RealtimeStopTimeUpdate(stopID: "B", departure: RealtimeStopTimeEvent(time: date("07:36:00")))
        for day in ["20260105", nil] {
            let live = try makeIndex().applying([metro(day: day, prediction)], at: date("07:20:00"))
            let updated = live.departures(atStop: "B", on: monday).filter { $0.update != nil }
            #expect(updated.map(\.id.startTime) == [ServiceTime("07:30:00")])
            #expect(updated.map(\.departureDelay) == [120])
        }
        #expect(try makeIndex().applying([metro(delay: 60)]).unmatchedUpdates.count == 1, "it could be any run")
    }

    @Test("Without a trip identifier, the route and the start time tell the run")
    func noTripID() throws {
        let live = try makeIndex().applying([metro(start: "07:40:00", trip: nil, route: "M1", delay: 60)])
        #expect(live.unmatchedUpdates.isEmpty)
        #expect(live.departures(atStop: "A", on: monday).filter { $0.update != nil }.map(\.id.startTime) == [ServiceTime("07:40:00")])
    }
}
