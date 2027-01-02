# LocomoSwift

<img src="https://github.com/user-attachments/assets/4a4a8f7a-360f-4b5d-ac4b-c3e9c54cae7d" alt="LocomoSwift Logo" width="150" align="right">

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FRailMapiOS%2FLocomoSwift%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/RailMapiOS/LocomoSwift)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FRailMapiOS%2FLocomoSwift%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/RailMapiOS/LocomoSwift)
[![Tests](https://github.com/RailMapiOS/LocomoSwift/actions/workflows/swift-tests.yaml/badge.svg)](https://github.com/RailMapiOS/LocomoSwift/actions/workflows/swift-tests.yaml)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

LocomoSwift is a Swift package that reads public transit data: it parses **GTFS Static** (GTFS Schedule) feeds and decodes **GTFS Realtime** trip updates, vehicle positions, and service alerts. It runs on iOS, macOS, tvOS, watchOS, visionOS, Linux, and Android.

It works with any GTFS provider and includes 29 presets, from SNCF, Paris, and Eurostar to Berlin, Rome, and Boston.

```swift
import LocomoSwift

let feed = try await Feed(from: .sncfTER)
let updates = try await RealtimeManager().fetchTripUpdates(from: .sncfTER)

print("\(feed.stops.count) stops, \(updates.count) live trips")
```

**Contents:** [Features](#features) · [Installation](#installation) · [Quick Start](#quick-start) · [Recipe: live delays at a station](#recipe-live-delays-at-a-station) · [GTFS support](#gtfs-data-support) · [Presets](#datasource-presets) · [Comparison](#how-it-compares) · [FAQ](#faq) · [Documentation](#documentation)

## Features

- **GTFS Static** — Parse ZIP or folder-based feeds: agencies, routes, stops, trips, stop times, calendars, calendar dates, shapes
- **GTFS Realtime v2.0** — Trip updates with stop time properties, vehicle positions with congestion / occupancy / multi-carriage details, service alerts with severity and translated text/images, and realtime shapes
- **Fast** — A feed with 745,000 stop times (TaM Montpellier) loads in less than 0.3 seconds on an Apple M2, on macOS and on Linux (release build, download excluded)
- **Tolerant** — Missing files and damaged rows do not make a feed fail: everything readable is loaded, and `feed.issues` lists the rest
- **Fast joins** — `FeedIndex` finds the stop times of a trip or a stop, and the points of a shape, without scanning the feed
- **Cross-platform** — Compiles on iOS / macOS / tvOS / watchOS / visionOS **and Linux** (server-side Swift, Vapor, Docker on x86_64 and ARM64), and for **Android** with the Swift SDK for Android
- **DataSource presets** — 29 pre-configured sources in Europe, the United States, and Australia; only the Swiss realtime feeds need a key
- **Custom DataSources** — Inject your own endpoints for any transit provider
- **API key support** — Built-in authentication via query parameters or HTTP headers
- **Actor-based concurrency** — Thread-safe realtime cache via Swift's `actor` model
- **Pluggable decoder** — `FeedMessageDecoding` lets you swap the protobuf pipeline for fixtures, compression, or alternative wire formats
- **i18n-ready** — `TranslatedString.text(for: Locale)` follows the GTFS-RT resolution rules (exact match → primary language → untagged fallback)
- **Forward-compatible enums** — `AlertCause`, `AlertEffect`, `OccupancyStatus`, `CongestionLevel`, etc. preserve unknown raw values via `.unrecognized(rawValue:)` instead of dropping them
- **Filesystem-free parsing** — Every static collection accepts a CSV string directly, no disk I/O required
- **Concurrent ZIP parsing** — GTFS files inside an archive are decoded in parallel via `async let`
- **Modular imports** — Import only what you need: static, realtime, or both
- **MapKit** — `LocomoSwiftMapKit` turns stops and shapes into coordinates, polylines, and regions for `MKMapView` and the SwiftUI `Map`

## Installation

Add LocomoSwift to your project via **Swift Package Manager**.

In your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/RailMapiOS/LocomoSwift.git", from: "2.2.0")
]
```

Then add the desired product to your target:

```swift
// Everything (GTFS Static + Realtime)
.product(name: "LocomoSwift", package: "LocomoSwift")

// GTFS Static only
.product(name: "LocomoSwiftGTFS", package: "LocomoSwift")

// GTFS Realtime only (includes LocomoSwiftGTFS as a dependency)
.product(name: "LocomoSwiftRT", package: "LocomoSwift")

// MapKit types for stops and shapes (Apple platforms, not included in LocomoSwift)
.product(name: "LocomoSwiftMapKit", package: "LocomoSwift")
```

## Quick Start

### Load a GTFS Static Feed

```swift
import LocomoSwiftGTFS

// From a preset DataSource
let feed = try await Feed(from: .sncfTER)

// From a custom URL
let url = URL(string: "https://example.com/gtfs.zip")!
let otherFeed = try await Feed(contentsOfURL: url)

// Access transit data
for agency in feed.agencies { print(agency.name) }
for route in feed.routes { print(route.shortName ?? "?") }
for stop in feed.stops { print(stop.name ?? "Unnamed") }
for shapeID in feed.shapes.shapeIDs { print("Shape: \(shapeID)") }
```

### Parse Without the Filesystem

When you already have GTFS data in memory, every collection accepts a CSV string directly:

```swift
import LocomoSwiftGTFS

let csv = """
stop_id,stop_name,stop_lat,stop_lon
S1,Alpha,48.8584,2.2945
S2,Bravo,48.8606,2.3376
"""

let stops = try Stops(from: csv)
```

The same pattern works for `Agencies`, `Routes`, `Trips`, `StopTimes`, `ServiceCalendars`, `CalendarDates`, and `Shapes`.

### Fetch GTFS Realtime Data

```swift
import LocomoSwiftRT

let manager = RealtimeManager()

// Trip updates — every field of the GTFS-RT schema is exposed
let updates = try await manager.fetchTripUpdates(from: .sncfTER)
for update in updates {
    let id = update.trip.tripID ?? "?"
    let firstDelay = update.stopTimeUpdates.first?.arrivalDelay ?? 0
    print("\(id): delay \(firstDelay)s")
}

// Vehicle positions, including per-carriage occupancy when the producer ships it
let positions = try await manager.fetchVehiclePositions(from: .tamMontpellier)
for position in positions {
    print("\(position.vehicle.id ?? "?") @ \(position.latitude ?? 0), \(position.longitude ?? 0)")
    for car in position.multiCarriageDetails {
        print("  Car \(car.carriageSequence): \(car.occupancyStatus ?? .noDataAvailable)")
    }
}

// Service alerts — text fields are TranslatedString
let alerts = try await manager.fetchServiceAlerts(from: .sncfTER)
for alert in alerts where alert.isActive() {
    let title = alert.headerText?.text(for: .current) ?? ""
    print("[\(alert.severityLevel ?? .unknown)] \(title)")
}
```

### Fetch a Whole Feed in One Call

```swift
let feed = try await manager.fetchFeed(from: .sncfTER, feedType: .tripUpdates)

print("GTFS-RT \(feed.header.gtfsRealtimeVersion)")
print("\(feed.tripUpdates.count) trip updates")
print("\(feed.serviceAlerts.count) alerts")
print("\(feed.shapes.count) realtime shapes")
if feed.header.incrementality == .differential {
    print("Deleted entities: \(feed.deletedEntityIDs)")
}
```

### Recipe: Live Delays at a Station

Combine the static feed with realtime updates to list the departures from a station:

```swift
import LocomoSwift

let feed = try await Feed(from: .sncfTER)
let updates = try await RealtimeManager().fetchTripUpdates(from: .sncfTER)
let live = FeedIndex(feed).applying(updates)

let today = ServiceDate(.now, in: feed.agency?.timeZone ?? .current)
let departures = feed.stops
    .filter { $0.name == "Rennes" } // the station and its platforms
    .flatMap { live.departures(atStop: $0.stopID, on: today) }
    .sorted { ($0.departure ?? .distantFuture) < ($1.departure ?? .distantFuture) }

for departure in departures {
    guard let time = departure.departure, time > .now else { continue }
    let delay = Int(departure.departureDelay ?? 0) / 60
    print(time, departure.trip?.headSign ?? departure.tripID, "+\(delay) min", departure.status)
}
```

Delays apply to the next stops of a trip, and canceled trips, skipped stops, platform changes, and added trips are taken into account. Keep the `FeedIndex`, and call `applying(_:)` again with each new set of updates.

### Create a Custom DataSource

```swift
import LocomoSwiftGTFS

let mySource = DataSource(
    identifier: "flixbus-de",
    displayName: "FlixBus Germany",
    staticFeedURL: URL(string: "https://example.com/gtfs.zip"),
    staticRefreshInterval: 86_400,    // 24 hours
    realtimeFeeds: [
        .tripUpdates: URL(string: "https://example.com/trip-updates.pb")!,
        .serviceAlerts: URL(string: "https://example.com/alerts.pb")!,
    ],
    realtimeCacheTTL: 60              // 60 seconds
)

let feed = try await Feed(from: mySource)
let updates = try await manager.fetchTripUpdates(from: mySource)
```

### Server-Side Swift / Vapor on Linux

Since 1.3.0, LocomoSwift compiles on Linux — perfect for a Vapor backend that aggregates feeds and exposes them over a REST API. Tested on `swift:6.2-jammy` Docker images for both x86_64 and ARM64 (Raspberry Pi, AWS Graviton).

```swift
import Vapor
import LocomoSwiftGTFS

func boot(_ app: Application) async throws {
    let feed = try await Feed(from: .sncfTER) // once, not for each request
    app.get("feeds", "sncf", "stops") { req in
        feed.stops.map(StopDTO.init)
    }
}
```

A real server also reads the schedule again from time to time: see the [Vapor example](Examples/VaporServer).

### Android

Since 2.1.0, LocomoSwift compiles for Android with Swift 6.4 or later and the [Swift SDK for Android](https://swift.org/documentation/articles/swift-sdk-for-android-getting-started.html):

```bash
swift build --swift-sdk aarch64-unknown-linux-android28 --static-swift-stdlib
```

To use it from a Kotlin app, build a dynamic library that exposes your own functions through JNI. Foundation needs OpenSSL, which comes with the Swift SDK but has to be linked:

```swift
.target(
    name: "MyBridge",
    dependencies: [.product(name: "LocomoSwiftGTFS", package: "LocomoSwift")],
    linkerSettings: [.linkedLibrary("ssl"), .linkedLibrary("crypto")]
)
```

Such a library takes about 55 MB (22 MB compressed), most of it for Foundation and its language data. [MapLibre on Android](Examples/MapLibre-Android) is a complete app.

### API Key Authentication

Some providers (like SBB, for realtime) require an API key. LocomoSwift supports two authentication methods:

```swift
// Option 1: Use a preset and inject your API key
let mySBB = DataSource.sbb.withAuthentication(
    .header(name: "Authorization", value: "Bearer YOUR_KEY")
)
let updates = try await manager.fetchTripUpdates(from: mySBB)

// Option 2: Create a fully custom source with header auth
let custom = DataSource(
    identifier: "my-provider",
    displayName: "My Provider",
    authentication: .header(name: "Authorization", value: "Bearer YOUR_TOKEN"),
    staticFeedURL: URL(string: "https://api.example.com/gtfs.zip"),
    realtimeFeeds: [
        .tripUpdates: URL(string: "https://api.example.com/trip-updates.pb")!,
    ]
)
```

Authentication is applied automatically to all requests (static downloads and realtime fetches).

## Modules

| Module | Import | Description |
|--------|--------|-------------|
| **LocomoSwift** | `import LocomoSwift` | Umbrella — re-exports `LocomoSwiftGTFS` and `LocomoSwiftRT` |
| **LocomoSwiftGTFS** | `import LocomoSwiftGTFS` | GTFS Static parsing: `Feed`, `DataSource`, `APIAuthentication`, models |
| **LocomoSwiftRT** | `import LocomoSwiftRT` | GTFS Realtime: `RealtimeManager`, mappers, models |
| **LocomoSwiftMapKit** | `import LocomoSwiftMapKit` | MapKit types for stops and shapes. Empty on Linux and Android |

## GTFS Data Support

| Component | File | Supported |
|-----------|------|:---------:|
| Agencies | `agency.txt` | ✅ |
| Stops | `stops.txt` | ✅ |
| Routes | `routes.txt` | ✅ |
| Trips | `trips.txt` | ✅ |
| Stop Times | `stop_times.txt` | ✅ |
| Calendar Dates | `calendar_dates.txt` | ✅ |
| Calendar | `calendar.txt` | ✅ |
| Shapes | `shapes.txt` | ✅ |
| Frequencies | `frequencies.txt` | ✅ |
| Transfers | `transfers.txt` | ✅ |
| Stations | `pathways.txt`, `levels.txt` | ✅ |
| Feed Info | `feed_info.txt`, `attributions.txt`, `licenses.txt` | ✅ |
| Translations | `translations.txt` | ✅ |
| Notices | `notices.txt`, `notice_assignments.txt`, `trip_segments.txt` | ✅ |
| Fares V1 | `fare_attributes.txt`, `fare_rules.txt` | ✅ |
| Fares V2 | `fare_products.txt`, `fare_media.txt`, `rider_categories.txt`, `fare_leg_rules.txt`, `fare_leg_join_rules.txt`, `fare_transfer_rules.txt`, `timeframes.txt`, `areas.txt`, `stop_areas.txt`, `networks.txt`, `route_networks.txt` | ✅ |
| On-demand services | `locations.geojson`, `location_groups.txt`, `location_group_stops.txt`, `booking_rules.txt` | ✅ |

These are all the files of the [GTFS reference](https://gtfs.org/documentation/schedule/reference/) as of April 2026. Any other text file, new in GTFS or specific to a producer, is listed in `feed.issues` as an `unsupportedFile`.

Fares, transfers, and translations are given as they are in the feed: LocomoSwift does not compute the price of a journey, for example.

## GTFS Realtime Support

GTFS-RT v2.0 is exposed as Swift types, except the experimental `stop` and `tripModifications` entities.

### Top-level entities

| Entity | Field | Supported |
|--------|-------|:---------:|
| Feed | header (version, incrementality, timestamp, feed_version) | ✅ |
| Feed | tripUpdate, vehicle, alert, shape | ✅ |
| Feed | stop, tripModifications (experimental in spec) | ❌ |
| Feed | isDeleted markers (DIFFERENTIAL) | ✅ |

### Trip updates

| Field | Supported |
|-------|:---------:|
| TripDescriptor (trip_id, route_id, direction_id, start_date, start_time, schedule_relationship, modified_trip) | ✅ |
| VehicleDescriptor (id, label, license_plate, wheelchair_accessible) | ✅ |
| StopTimeUpdate (stop_id, stop_sequence, arrival, departure, departure_occupancy_status, schedule_relationship, stop_time_properties) | ✅ |
| StopTimeEvent (delay, time, uncertainty, scheduled_time) | ✅ |
| StopTimeProperties (assigned_stop_id, stop_headsign, pickup_type, drop_off_type) | ✅ |
| TripProperties (trip_id, start_date, start_time, shape_id, trip_headsign, trip_short_name) | ✅ |
| trip-level delay, timestamp | ✅ |

### Vehicle positions

| Field | Supported |
|-------|:---------:|
| Position (latitude, longitude, bearing, odometer, speed) | ✅ |
| current_stop_sequence, stop_id, current_status | ✅ |
| congestion_level, occupancy_status, occupancy_percentage | ✅ |
| multi_carriage_details (per-carriage label, occupancy, sequence) | ✅ |

### Service alerts

| Field | Supported |
|-------|:---------:|
| cause, effect, severity_level | ✅ |
| header_text, description_text, url (TranslatedString) | ✅ |
| tts_header_text, tts_description_text | ✅ |
| cause_detail, effect_detail (TranslatedString) | ✅ |
| image (TranslatedImage), image_alternative_text | ✅ |
| active_period (TimeRange) | ✅ |
| informed_entity (route, route_type, trip, stop, agency, direction) | ✅ |

## DataSource Presets

| Preset | Identifier | Static | Realtime | Auth Required | Static Refresh | RT Cache TTL |
|--------|-----------|:------:|:--------:|:-------------:|:--------------:|:------------:|
| `.sncfTER` | `sncf-ter` | ✅ | Trip Updates, Alerts | ❌ | 24h | 120s |
| `.sncfTGV` | `sncf-tgv` | ✅ | Trip Updates, Alerts | ❌ | 24h | 120s |
| `.sncfIntercites` | `sncf-intercites` | ✅ | Trip Updates, Alerts | ❌ | 24h | 120s |
| `.breizhgoTER` | `breizhgo-ter` | ✅ | Trip Updates, Alerts | ❌ | 24h | 120s |
| `.tamMontpellier` | `tam-montpellier` | ✅ | All three | ❌ | 7 days | 60s |
| `.sbb` | `sbb` | ✅ | Trip Updates, Alerts | Realtime only | 3 days | 60s |
| `.trenitaliaFrance` | `trenitalia-fr` | ✅ | Trip Updates | ❌ | 24h | 60s |
| `.eurostar` | `eurostar` | ✅ | Trip Updates, Alerts | ❌ | 24h | 60s |
| `.flixbus` | `flixbus-eu` | ✅ | Trip Updates | ❌ | 24h | 60s |
| `.idfMobilites` | `idf-mobilites` | ✅ | — | ❌ | 24h | — |
| `.starRennes` | `star-rennes` | ✅ | All three | ❌ | 24h | 60s |
| `.naolibNantes` | `naolib-nantes` | ✅ | Trip Updates, Alerts | ❌ | 24h | 60s |
| `.tisseoToulouse` | `tisseo-toulouse` | ✅ | Trip Updates, Alerts | ❌ | 24h | 60s |
| `.ileviaLille` | `ilevia-lille` | ✅ | Trip Updates | ❌ | 24h | 60s |
| `.lignesAzurNice` | `lignes-azur-nice` | ✅ | Trip Updates, Vehicle Positions | ❌ | 24h | 60s |
| `.bibusBrest` | `bibus-brest` | ✅ | All three | ❌ | 24h | 60s |
| `.ctsStrasbourg` | `cts-strasbourg` | ✅ | — | ❌ | 24h | — |
| `.renfe` | `renfe` | ✅ | Trip Updates, Vehicle Positions | ❌ | 24h | 60s |
| `.renfeCercanias` | `renfe-cercanias` | ✅ | All three | ❌ | 24h | 60s |
| `.cpPortugal` | `cp-portugal` | ✅ | — | ❌ | 24h | — |
| `.carrisMetropolitana` | `carris-metropolitana` | ✅ | Vehicle Positions, Alerts | ❌ | 24h | 60s |
| `.romaMobilita` | `roma-mobilita` | ✅ | All three | ❌ | 24h | 60s |
| `.pidPrague` | `pid-prague` | ✅ | All three | ❌ | 24h | 60s |
| `.vbbBerlin` | `vbb-berlin` | ✅ | Trip Updates | ❌ | 24h | 60s |
| `.ovapiNetherlands` | `ovapi-nl` | ✅ | All three | ❌ | 24h | 60s |
| `.enturNorway` | `entur-norway` | ✅ | All three | ❌ | 24h | 60s |
| `.hslHelsinki` | `hsl-helsinki` | ✅ | All three | ❌ | 24h | 60s |
| `.mbtaBoston` | `mbta-boston` | ✅ | All three | ❌ | 24h | 60s |
| `.translinkQueensland` | `translink-seq` | ✅ | All three | ❌ | 24h | 60s |

> **Note:** SNCF publishes TER, TGV, and Intercités in one feed, so the three `.sncf…` presets load the same data. Filter by route or agency to separate them.

> **Note:** The SBB timetable needs no key, but its realtime feeds do. Register at [opentransportdata.swiss](https://opentransportdata.swiss) to obtain one, then use `.sbb.withAuthentication(...)`.

> **Note:** `.sbb`, `.idfMobilites`, `.carrisMetropolitana`, `.romaMobilita`, `.vbbBerlin`, `.ovapiNetherlands`, `.enturNorway`, `.hslHelsinki`, and `.translinkQueensland` cover whole regions or countries, with 5 to 20 million stop times. Load them on a server rather than on a phone.

## Examples

- [Departure server](Examples/VaporServer): the next departures of a station with their delays, with [Vapor](https://vapor.codes)
- [MCP server](Examples/MCPServer): lets an AI such as Claude look up stops and next departures, with the [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk)
- [MapLibre on iOS](Examples/MapLibre-iOS): a Eurostar train on a [MapLibre](https://maplibre.org) map, in SwiftUI
- [MapLibre on Android](Examples/MapLibre-Android): the same map in Kotlin, where LocomoSwift reads the schedule

## How It Compares

Swift packages that read GTFS, as of December 2026:

| | LocomoSwift | [Transit](https://github.com/richwolf/transit) | [GTFS](https://github.com/emma-k-alexandra/GTFS) |
|---|:---:|:---:|:---:|
| GTFS Static | ✅ | ✅ | ✅ |
| GTFS Realtime | ✅ Swift types | ❌ | ✅ generated protobuf types |
| Downloads feeds | ✅ | ❌ | ❌ |
| Provider presets | ✅ | ❌ | ❌ |
| Last code change | 2026 | 2022 | 2021 |

Choose another tool if you need trip planning (LocomoSwift does no routing), the price of a journey (fares are read, but not computed), or a database-backed store: feeds are held in memory.

## FAQ

**What happens when a feed is incomplete or has errors?**
It loads anyway, without the parts that cannot be read, and `feed.issues` tells what is missing: `stops.txt:12: skippedRow (3 times)`. Loading fails only if nothing usable is found. To reject any feed with a problem, use `Feed(contentsOfURL: url, mode: .strict)`.

**How do I parse a GTFS feed in Swift?**
Call `try await Feed(contentsOfURL: url)` with a ZIP URL, a local ZIP, or a folder of GTFS text files.

**How do I read GTFS Realtime in Swift?**
Describe the endpoints in a `DataSource`, then call `fetchTripUpdates(from:)`, `fetchVehiclePositions(from:)`, or `fetchServiceAlerts(from:)` on a `RealtimeManager`. Protobuf decoding and caching are handled for you.

**How do I get SNCF train data in Swift?**
Use the `.sncfTER` preset. It needs no API key.

**Does it work on a server?**
Yes. CI runs the tests on Linux x86_64 and ARM64, so it can be used from Vapor or any server-side Swift app.

**Does it work on Android?**
Yes, with Swift 6.4 or later: see [Android](#android). CI checks that it compiles, but does not run the tests there.

**How do I get the date of a stop time?**
GTFS times belong to a service day: 1:30 AM on last night's train is `25:30:00`. `StopTime.arrival` and `.departure` are therefore a `ServiceTime`, not a `Date`. Call `stopTime.departure?.date(on: day, in: agency.timeZone)`, which takes clock changes into account.

**Are realtime delays merged into the static feed?**
Yes: `FeedIndex(feed).applying(updates)` gives the live departures from a stop and the live stops of a trip, as in the [recipe](#recipe-live-delays-at-a-station). The feed itself is not modified.

**How do I find the stops of a trip, or the trips at a stop?**
Create a `FeedIndex(feed)` once, then call `stopTimes(forTrip:)` or `stopTimes(atStop:)`. Filtering `feed.stopTimes` works too, but reads the whole collection each time.

**What about a metro that runs every 5 minutes?**
Some feeds describe such a line with a single trip and a line in `frequencies.txt`. `live.departures(atStop:on:)` gives every departure, while `stopTimes(atStop:)` only gives the model. If `departure.frequency` is not `nil` and not `isExact`, the times are approximate: show "every 5 min" instead.

**How do I draw a trip on a map?**
Import `LocomoSwiftMapKit`, then use `index.mapPolyline(forShape:)` in a SwiftUI `Map`, or `index.polyline(forShape:)` with `MKMapView`. The shape is `trip.shapeID`; many railways do not publish shapes, so [draw lines between the stops](Sources/LocomoSwiftMapKit/LocomoSwiftMapKit.docc/LocomoSwiftMapKit.md#feeds-without-shapes) in that case.

**Which days does a trip run?**
Those when its `serviceID` is in `feed.activeServices(on: day)`, which combines `calendar.txt` and `calendar_dates.txt`.

## Documentation

LocomoSwift ships with a full **DocC** catalogue for each module:

- [`LocomoSwiftGTFS`](Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc) — [Getting Started](Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc/GettingStarted.md), [Configuring Data Sources](Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc/DataSourceConfiguration.md), [Working with Shapes](Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc/WorkingWithShapes.md), [Migrating to 2.0](Sources/LocomoSwiftGTFS/LocomoSwiftGTFS.docc/MigratingTo2.md)
- [`LocomoSwiftRT`](Sources/LocomoSwiftRT/LocomoSwiftRT.docc) — [Fetching Realtime Data](Sources/LocomoSwiftRT/LocomoSwiftRT.docc/FetchingRealtimeData.md)
- [`LocomoSwiftMapKit`](Sources/LocomoSwiftMapKit/LocomoSwiftMapKit.docc/LocomoSwiftMapKit.md)

API documentation is built for each release by the [Swift Package Index](https://swiftpackageindex.com/RailMapiOS/LocomoSwift). Changes are listed in the [changelog](CHANGELOG.md), and [llms.txt](llms.txt) summarises the package for AI assistants.

To preview locally, open the package in Xcode and choose **Product > Build Documentation** (⌃⇧⌘D).

## Contributing

Contributions are welcome, and adding your local network as a preset is a good first one. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Acknowledgments

This project builds on the original [Transit](https://github.com/richwolf/transit) package by Rich Wolf. Many thanks for the foundational work on GTFS parsing in Swift.

## License

LocomoSwift is available under the MIT License. See the [LICENSE](LICENSE) file for more information.
