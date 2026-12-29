# Getting Started with LocomoSwiftGTFS

Learn how to install LocomoSwift, load your first GTFS feed, and access transit data.

## Overview

LocomoSwiftGTFS makes it easy to parse GTFS Static feeds from ZIP archives hosted online or from local directories. This guide walks you through installation and basic usage.

## Add the Package

Add LocomoSwift to your `Package.swift` dependencies:

```swift
dependencies: [
    .package(url: "https://github.com/RailMapiOS/LocomoSwift.git", from: "2.1.0")
]
```

Then add the product to your target. You can choose between three options:

```swift
// GTFS Static only
.product(name: "LocomoSwiftGTFS", package: "LocomoSwift")

// GTFS Realtime only (includes LocomoSwiftGTFS)
.product(name: "LocomoSwiftRT", package: "LocomoSwift")

// Everything (Static + Realtime)
.product(name: "LocomoSwift", package: "LocomoSwift")
```

## Load a Feed from a Preset

The simplest way to get started is with a built-in ``DataSource`` preset:

```swift
import LocomoSwiftGTFS

let feed = try await Feed(from: .sncfTER)
```

This downloads the SNCF TER GTFS ZIP, parses all supported files, and removes the download when done.

## Load a Feed from a URL

You can also load from any URL pointing to a GTFS ZIP archive:

```swift
let url = URL(string: "https://example.com/transit/gtfs.zip")!
let feed = try await Feed(contentsOfURL: url)
```

Or from a local directory containing extracted GTFS text files:

```swift
let directoryURL = URL(fileURLWithPath: "/path/to/gtfs-files/")
let feed = try await Feed(contentsOfURL: directoryURL)
```

## Handle Incomplete Feeds

Published feeds are often incomplete: a file is missing, a row is cut short, a date is misspelled. By default, a feed loads without the parts that cannot be read, and ``Feed/issues`` lists them:

```swift
let feed = try await Feed(contentsOfURL: url)
for issue in feed.issues {
    print(issue) // stops.txt:12: skippedRow (3 times)
}

let isMissingStops = feed.issues.contains { $0.kind == .missingFile && $0.file == "stops.txt" }
```

A row is left out only if it cannot be trusted: broken quotes, shifted fields, or no identifier. An invalid value becomes `nil` or a default, and the rest of its row is kept. Loading still fails if the feed cannot be opened or contains nothing usable.

To reject a feed at its first problem, use the strict mode:

```swift
do {
    let feed = try await Feed(contentsOfURL: url, mode: .strict)
} catch let issue as FeedIssue {
    print(issue) // stops.txt:12: invalidValue stop_lat "north"
}
```

Initializers that read a single file, such as `Stops(from:)`, are always strict.

## Access Transit Data

Once loaded, the ``Feed`` struct provides access to all parsed GTFS data:

```swift
for agency in feed.agencies {
    print("\(agency.name) — \(agency.url)")
}

for route in feed.routes {
    print("Route \(route.shortName ?? "?"): \(route.name ?? "Unnamed") (\(route.type))")
}

print("Total stops: \(feed.stops.count)")

for trip in feed.trips.prefix(5) {
    print("Trip \(trip.tripID) — \(trip.headSign ?? "unknown")")
}

for shapeID in feed.shapes.shapeIDs {
    print("Shape \(shapeID): \(feed.shapes.pointsForShape(shapeID).count) points")
}
```

Each collection can be used like an array. It is empty when the feed does not have the file: many feeds have no shapes, for example.

The files that few feeds have are there too:

```swift
print(feed.feedInfo?.publisherName ?? "?", feed.feedInfo?.endDate ?? "?")

for product in feed.fareProducts {
    print(product.name ?? product.fareProductID, product.amount, product.currency)
}

let slowTransfers = feed.transfers.filter { ($0.minimumTime ?? 0) > 300 }
```

A file that is not part of the GTFS reference is not read. ``Feed/issues`` lists it, so that you know that the feed holds something more:

```swift
let ignored = feed.issues.filter { $0.kind == .unsupportedFile }.map(\.file)
```

## Join Trips, Stops, and Shapes

GTFS files refer to each other by ID. ``FeedIndex`` reads the feed once, then answers each lookup without scanning it:

```swift
let index = FeedIndex(feed)

for stopTime in index.stopTimes(forTrip: "T42") {
    print(index.stop(stopTime.stopID)?.name ?? "?")
}

let calls = index.stopTimes(atStop: "S1")   // every trip calling at S1, whatever the day
let path = index.points(forShape: "SH1")    // ready to draw
```

Build the index once and keep it. It is a snapshot, so create a new one when the feed changes.

## Parse In-Memory CSV

When you already have GTFS data in memory (custom transport, decompressed bundle, generated fixtures…) you can skip the filesystem entirely. Every collection accepts a CSV string directly:

```swift
let csv = """
stop_id,stop_name,stop_lat,stop_lon
S1,Alpha,48.8584,2.2945
S2,Bravo,48.8606,2.3376
"""

let stops = try Stops(from: csv)
```

The same pattern works for ``Agencies``, ``Routes``, ``Trips``, ``StopTimes``, ``ServiceCalendars``, ``CalendarDates``, and ``Shapes``. The rows of the other files are read with ``FeedRow/rows(from:)``, as in `Transfer.rows(from: csv)`.

## Times and Service Days

GTFS times count from the start of the service day and may exceed 24 hours: a 1:30 AM stop on last night's train is written `25:30:00`. ``StopTime/arrival`` and ``StopTime/departure`` are therefore a ``ServiceTime``, which has no date. Days are a ``ServiceDate``, which has no time zone.

A trip runs on the days its ``Trip/serviceID`` is active. ``Feed/activeServices(on:)`` combines the weekly patterns of `calendar.txt` with the exceptions of `calendar_dates.txt`:

```swift
let timeZone = feed.agency?.timeZone ?? .current
let today = ServiceDate(.now, in: timeZone)
let services = feed.activeServices(on: today)
let index = FeedIndex(feed)

for stopTime in index.stopTimes(atStop: "S1") {
    guard let trip = index.trip(stopTime.tripID), services.contains(trip.serviceID),
          let departure = stopTime.departure?.date(on: today, in: timeZone) else { continue }
    print(trip.headSign ?? trip.tripID, departure)
}
```

This code leaves out the trips that run at a frequency, such as every 5 minutes: their stop times are only a model, see ``Frequency``. `departures(atStop:on:)`, in `LocomoSwiftRT`, handles them.

Trips past midnight belong to the service of the day before: at 1 AM, look at both days. The raw data is in ``Feed/serviceCalendars`` and ``Feed/calendarDates``; a feed may provide either or both.

## Keep the Downloaded File

By default, the downloaded ZIP file is removed after parsing. To keep it in the temporary directory of the system, for debugging:

```swift
let feed = try await Feed(contentsOfURL: url, keepFiles: true)
```

## Working with Route Colors

Routes carry their brand colors as ``LSColor`` — a portable RGBA value type that works on every platform LocomoSwift supports, including Linux.

```swift
if let color = route.color {
    print("RGBA: \(color.red), \(color.green), \(color.blue), \(color.alpha)")
}
```

On Apple platforms, a convenience getter bridges to `CGColor` for direct use with UIKit / AppKit / SwiftUI:

```swift
#if canImport(CoreGraphics)
let cg = route.color?.cgColor
#endif
```

## Use on Linux / Server-Side

Since version 1.3.0, LocomoSwiftGTFS compiles and runs on Linux, making it usable from a server-side Swift app — for example a Vapor backend that aggregates GTFS feeds and exposes them over a REST API:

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

A real server also reads the schedule again from time to time: see the [Vapor example](https://github.com/RailMapiOS/LocomoSwift/tree/main/Examples/VaporServer).

Tested on Linux x86_64 and ARM64 (Raspberry Pi 4/5, AWS Graviton) via the `swift:6.2-jammy` Docker image.

## Migrating From 1.x

See <doc:MigratingTo2>.

## Migrating from 1.2.x

Version 1.3.0 introduces a small breaking change to drop CoreGraphics from the package's surface:

| Before (1.2.x) | After (1.3.0) | Migration |
|---|---|---|
| `Route.color: CGColor?` | `Route.color: LSColor?` | Use `route.color?.cgColor` for the previous Apple-only `CGColor` |
| `Route.textColor: CGColor?` | `Route.textColor: LSColor?` | Same as above |
| `Stop.latitude: CLLocationDegrees?` | `Stop.latitude: Double?` | Transparent — `CLLocationDegrees` is a typealias for `Double` |
| `ShapePoint.latitude` / `.longitude` | Same | Same |

If your app only used `route.color` for SwiftUI / UIKit display, the migration is one line per call site:

```swift
// Before
imageView.tintColor = UIColor(cgColor: route.color!)

// After
imageView.tintColor = UIColor(cgColor: route.color!.cgColor)
```

## Next Steps

- Learn about configuring custom data sources in <doc:DataSourceConfiguration>
- Explore GTFS Realtime support with `LocomoSwiftRT`
