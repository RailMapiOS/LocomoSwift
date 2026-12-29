# Changelog

This project follows [Semantic Versioning](https://semver.org).
Earlier versions are described on the [releases page](https://github.com/RailMapiOS/LocomoSwift/releases).

## 2.2.0 — 2026-12-29

### Added

- Every file of the GTFS reference is read, 36 instead of 8: `feed.frequencies`, `transfers`, `pathways`, `levels`, `feedInfo`, `translations`, `attributions`, `licenses`, notices, both versions of fares, and on-demand services. The README lists them all.
- `departures(atStop:on:)` and `stopTimes(forTrip:on:)` give each run of a trip described in `frequencies.txt`, with its own realtime updates. A metro that runs every 5 minutes used to have a single departure. `LiveStopTime.frequency` tells such a trip apart.
- `Feed.issues` lists the text files that LocomoSwift does not read, as `unsupportedFile`. They do not make loading fail in strict mode.
- `StopTimes.onDemand` has the columns of `stop_times.txt` for on-demand services, and `Route.networkID` the fare network of a route.

### Changed

- `FeedIssue.Kind`, `StopTimeField`, and `RouteField` have new cases. A `switch` without a `default` must handle them.
- `Feed.issues` is no longer empty for a valid feed with files specific to its producer. To look for mistakes only, leave out the `unsupportedFile` kind.

## 2.1.0 — 2026-12-27

### Added

- `LocomoSwiftMapKit`, a module that gives the coordinates of stops and shapes, and the polyline and region of a shape, as MapKit types. The `LocomoSwift` module does not include it.
- LocomoSwift compiles for Android with Swift 6.4 or later. The README tells how to use it from a Kotlin app.

### Fixed

- A point of `shapes.txt` more than 10 km away from a line that is otherwise continuous is left out, and listed in `Feed.issues`. The Eurostar shape from Paris to Dortmund has one. In strict mode, loading fails on it.
- The MapKit example of *Working with Shapes* did not compile.

### Changed

- ZIPFoundation 0.9.21 or later is required. It fixes crashes and endless loops on damaged archives.

## 2.0.0 — 2026-12-27

The [migration guide](https://github.com/RailMapiOS/LocomoSwift/blob/main/Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc/MigratingTo2.md) shows how to update your code.

### Added

- `ServiceTime`, a time in a service day, which may go beyond 24 hours. `date(on:in:)` gives the actual moment, clock changes included.
- `ServiceDate`, a day without a time or a time zone.
- `FeedIndex.applying(_:)` combines the schedule with realtime trip updates. `departures(atStop:on:)` and `stopTimes(forTrip:on:)` give scheduled and estimated times, cancellations, skipped stops, platform changes, and added trips.
- In strict mode, the error is a `FeedIssue` that gives the file, line, column, and value at fault.
- `Trip` can be created with all its fields.
- `Feed.activeServices(on:)` lists the services that run on a day, from `calendar.txt` and `calendar_dates.txt`.

### Changed

- **Breaking:** the collections of a `Feed` are no longer optional, and can be used like arrays: write `feed.stops.count` instead of `feed.stops?.stops.count ?? 0`. A missing file gives an empty collection.
- **Breaking:** the `id` of an `Agency`, `Route`, `Stop`, or `Trip` is its GTFS identifier instead of a random `UUID`. Two equal values used to have different hashes, so sets and dictionaries could not find them. Equality now covers every field.
- **Breaking:** `Trip.direction` is a `Direction` and `Trip.bikesAllowed` a `BikesAllowed`, instead of strings. `Trip.isAccessible` becomes `Trip.accessibility`, an `Accessibility`.
- **Breaking:** `Direction.outbound` is 0 and `.inbound` is 1, like the examples of the GTFS reference. They were swapped.
- **Breaking:** `Accessibility.none` becomes `.notAccessible`. On an optional value, `.none` also meant that there was no value.
- **Breaking:** `Route.pickupPolicy` and `.dropOffPolicy` are a `ContinuousBoarding`, which replaces `PickupDropOffPolicy`.
- **Breaking:** `StopTime.arrival` and `.departure` are a `ServiceTime` instead of a `Date` on 2000-01-01. `StopTime.timeZone` is gone, and `StopTimes(from:)` no longer takes a time zone.
- **Breaking:** `CalendarDate.date`, `ServiceCalendar.startDate`, and `.endDate` are a `ServiceDate`. They used to be midnight in the time zone of the device, so a server and a phone could disagree on the day.
- **Breaking:** `StopTime.pickupType`, `dropOffType`, `continuousPickup`, `continuousDropOff`, `timePointType`, and `CalendarDate.exceptionType` are enumerations instead of integers.
- **Breaking:** `ShapePoint.latitude` and `.longitude` are no longer optional. A point without coordinates is left out, and listed in `feed.issues`. So is a calendar exception of an unknown type.
- **Breaking:** the `id` of a `StopTime`, `ShapePoint`, or `CalendarDate` comes from its GTFS identifiers instead of a random `UUID`, and two of them are equal when all their fields are.

### Removed

- **Breaking:** `Feed(agencices:)`, replaced by `Feed(agencies:)` in 1.5.
- **Breaking:** `Feed.applyRealtimeUpdates` and `Feed.realtimeStatus(for:)`, which had no effect. Use `FeedIndex.applying(_:)`.
- **Breaking:** `LSAssignError`, replaced by `FeedIssue`.
- **Breaking:** the `nonstandard` property of every row, which was never filled.
- **Breaking:** `StopTime.realtimeArrivalDelay`, `realtimeDepartureDelay`, `predictedArrival`, and `predictedDeparture`, which always answered that there was no delay.

### Performance

- A stop time takes 88 bytes instead of 232, a shape point 48 instead of 104. Loading the TaM Montpellier feed (745,000 stop times) takes 149 MB of memory instead of 262, and 0.13 seconds instead of 0.26 on an Apple M2.

## 1.5.0 — 2026-12-27

### Added

- Incomplete and damaged feeds load as far as possible, and `Feed.issues` lists what was missing or unreadable, with the file, line, and column. Feeds with missing files, malformed rows, or invalid values used to fail entirely.
- `Feed(contentsOfURL:mode:)` and `Feed(from:mode:)`: pass `.strict` to fail at the first problem.
- Files that are not in UTF-8 are converted. In a ZIP file, they used to be ignored silently.
- Feed addresses no longer need to end in `.zip`, and file names may be capitalized.
- `Feed(agencies:)`, which replaces the misspelled `Feed(agencices:)`.
- 23 presets that need no key. France: Trenitalia, Île-de-France Mobilités, Rennes, Nantes, Toulouse, Lille, Nice, Brest, and Strasbourg. Europe: Eurostar, FlixBus, Renfe, Renfe Cercanías, CP, Carris Metropolitana, Rome, Prague, Berlin-Brandenburg, the Netherlands, Norway, and Helsinki. Elsewhere: Boston and South East Queensland.

### Changed

- **Check when upgrading:** loading a feed no longer throws when a file is missing or a row is invalid. Check `feed.issues`, or use the strict mode.
- The strict mode, and the initializers that read a single file, reject a row without its identifier. It used to be loaded with an empty one.
- An address that is not a file is always read as a ZIP file.
- Loading a feed no longer prints to the console.

### Fixed

- `Feed(from:)` sends the key of a source that uses `.header` authentication. Only realtime requests used to carry it. The key is not passed on when the provider redirects to another server.
- A file altered inside a ZIP archive is detected by its checksum. It used to be read as if it were valid.
- A folder and a ZIP file with the same contents now load the same way.
- The SBB preset points to the provider's current addresses. The previous ones no longer exist. Its key is now sent as `.header(name: "Authorization", value: "Bearer YOUR_KEY")`, and only the realtime feeds need it.

### Performance

- All files use the byte parser, and are read, unzipped, and parsed at the same time. The SNCF feed (383,000 stop times, 368,000 service dates) loads in 0.20 seconds instead of 0.68 on an Apple M2, and in 0.29 instead of 1.31 on Linux.
- Long identifiers repeated across rows share their storage.

### Deprecated

- `Feed(agencices:)`: use `Feed(agencies:)`.

## 1.4.0 — 2026-12-27

### Added

- `calendar.txt` support: `Feed.serviceCalendars`, `ServiceCalendars`, `ServiceCalendar`. A feed folder may now omit `calendar_dates.txt` when it has `calendar.txt`.
- Extended route types (100–1799) are mapped to the closest basic `RouteType`; the published code is kept in `Route.rawType`. A single one used to make the whole feed fail.
- `FeedIndex`: fast lookups by ID, and joins from trips and stops to stop times and from shapes to points.

### Fixed

- Times past midnight (`25:30:00`) are no longer dropped. They fall on 2000-01-02, the day after the reference day.
- An unknown column in `stop_times.txt` no longer makes the whole feed fail.
- `shape_dist_traveled` and `timepoint` in `stop_times.txt`, and `location_type` and `wheelchair_boarding` in `stops.txt`, are now decoded.
- Quoted CSV fields may contain escaped quotes (`""`) and line breaks, and a UTF-8 byte order mark no longer hides the first column.
- `Stop` equality compared a latitude to a longitude, so a stop was not equal to itself.
- `StopTime` equality now includes the stop sequence, so two visits to the same stop in one trip differ.
- The TaM Montpellier preset points to the operator's current URLs.

### Performance

- Times and dates no longer go through `DateFormatter`, which took most of the loading time. `calendar_dates.txt` parses about 40 times faster.
- `stop_times.txt` and `shapes.txt` are read straight from their bytes. With both changes, `stop_times.txt` parses several hundred times faster than in 1.3.1.
