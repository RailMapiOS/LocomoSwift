# Migrating to 2.0

Update code written for LocomoSwift 1.x.

## Overview

Version 2.0 stores times and days as GTFS defines them, uses less memory, and combines schedules with realtime updates. The compiler points out most of the changes. Start with those it does not.

## Code That Compiles but Changes Meaning

**Comparing a collection with `nil`.** The collections of a ``Feed`` are never `nil`. The compiler only gives a warning:

```swift
// 1.x
if feed.shapes == nil { print("No shapes") }

// 2.0
if feed.shapes.isEmpty { print("No shapes") }
```

**Catching errors in strict mode.** A missing file, a malformed row, or an invalid value now throws a ``FeedIssue``. ``LSError`` remains for feeds that cannot be downloaded or opened, or have nothing usable:

```swift
do {
    feed = try await Feed(contentsOfURL: url, mode: .strict)
} catch let issue as FeedIssue {
    print(issue.file, issue.line ?? 0, issue.column ?? "")
}
```

The same goes for initializers that read a single file, such as `Stops(from:)`.

**Reading a direction from its number.** `Direction(rawValue: 0)` is now ``Direction/outbound``, and 1 is ``Direction/inbound``. They were swapped.

**Comparing rows.** Two rows are equal when all their fields are. Some fields used to be ignored, such as the direction of a trip.

## Collections

Use the collections of a feed like arrays:

```swift
// 1.x
let count = feed.stops?.stops.count ?? 0
let trip = feed.trips?.trips.first { $0.tripID == "T42" }

// 2.0
let count = feed.stops.count
let trip = feed.trips.first { $0.tripID == "T42" }
```

A missing file gives an empty collection. If the file is required, ``Feed/issues`` says so.

`Feed(agencices:)` is gone. Use `Feed(agencies:)`, without `try`.

## Times

``StopTime/arrival`` and ``StopTime/departure`` are a ``ServiceTime``, not a `Date` on January 1, 2000. Give the day of the trip to get a date:

```swift
// 1.x
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = stopTime.timeZone
let time = calendar.dateComponents([.hour, .minute], from: stopTime.departure!)

// 2.0
let time = stopTime.departure!                    // time.hour, time.minute
let date = time.date(on: day, in: timeZone)       // the actual moment
```

`time.hour` is 24 or more past midnight: 1:30 AM on last night's train is `25:30:00`. Display `time.hour % 24`, or format the date.

The time zone is no longer repeated on each stop time. Use the one of ``Feed/agency``. `StopTimes(from:)` does not take it anymore.

## Days

``CalendarDate/date``, ``ServiceCalendar/startDate``, and ``ServiceCalendar/endDate`` are a ``ServiceDate``, not midnight in the time zone of the device. To know what runs on a day, you no longer need to combine them:

```swift
let today = ServiceDate(.now, in: feed.agency?.timeZone ?? .current)
let services = feed.activeServices(on: today)
let trips = feed.trips.filter { services.contains($0.serviceID) }
```

## Identifiers

The `id` of an ``Agency``, ``Route``, ``Stop``, or ``Trip`` is its GTFS identifier. ``StopTime``, ``ShapePoint``, and ``CalendarDate`` combine two fields, such as the trip and the position of the stop.

They used to be random `UUID`s, which changed each time the feed was loaded. If you stored them, load the data again.

Identifiers are unique within a feed only. If you mix several feeds, add the name of the feed.

## Codes

Numbers and strings become enumerations. A code that GTFS does not define is read as `nil`, and listed in ``Feed/issues``.

| Property | 1.x | 2.0 |
|---|---|---|
| `StopTime.pickupType`, `dropOffType` | `Int?` | ``BoardingType`` |
| `StopTime.continuousPickup`, `continuousDropOff` | `Int?` | ``ContinuousBoarding`` |
| `Route.pickupPolicy`, `dropOffPolicy` | `PickupDropOffPolicy?` | ``ContinuousBoarding`` |
| `StopTime.timePointType` | `Int?` | ``TimePointType`` |
| `CalendarDate.exceptionType` | `Int` | ``ServiceExceptionType`` |
| `Trip.direction` | `String?` | ``Direction`` |
| `Trip.isAccessible` | `String?` | `Trip.accessibility`, an ``Accessibility`` |
| `Trip.bikesAllowed` | `String?` | ``BikesAllowed`` |

To get the number back, for example to store it, use `rawValue`.

`Accessibility.none` is now ``Accessibility/notAccessible``. Check comparisons such as `stop.accessibility == .none`: they still compile, but always meant that there is no value, not that there is no access.

## Shapes

``ShapePoint/latitude`` and ``ShapePoint/longitude`` are not optional anymore. Points without coordinates are left out when a feed is loaded.

## Realtime

`Feed.applyRealtimeUpdates` and `Feed.realtimeStatus(for:)` had no effect, and are gone. So are the predicted times of `StopTime`, which were always the scheduled ones. With `import LocomoSwift` or `import LocomoSwiftRT`, combine the updates with an index:

```swift
let live = FeedIndex(feed).applying(updates)
for departure in live.departures(atStop: "S1", on: today) {
    print(departure.departure ?? "?", departure.departureDelay ?? 0, departure.status)
}
```

## Also Removed

- `nonstandard`, which was never filled.
- `LSAssignError`, replaced by ``FeedIssue``.
- `Route.pickupDropOffPolicyFrom(string:)`.
