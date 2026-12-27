# ``LocomoSwiftGTFS``

Parse GTFS Static feeds from ZIP archives or local directories, and configure transit data sources with optional API key authentication.

## Overview

**LocomoSwiftGTFS** provides everything you need to load and work with GTFS Static data:

- Download and extract GTFS ZIP feeds from remote URLs
- Parse standard GTFS files (`agency.txt`, `routes.txt`, `stops.txt`, `trips.txt`, `stop_times.txt`, `calendar.txt`, `calendar_dates.txt`, `shapes.txt`)
- Configure data sources with ``DataSource`` presets or custom endpoints
- Authenticate with API keys via query parameters or HTTP headers
- Manage static feed refresh intervals and realtime cache TTLs

```swift
import LocomoSwiftGTFS

// Load from a preset
let feed = try await Feed(from: .sncfTER)

// Load from a custom URL
let url = URL(string: "https://example.com/gtfs.zip")!
let feed = try await Feed(contentsOfURL: url)

// Load from a source that requires an API key
let source = DataSource(
    identifier: "my-provider",
    displayName: "My Provider",
    authentication: .queryParam(name: "api_key", value: "YOUR_KEY"),
    staticFeedURL: URL(string: "https://example.com/gtfs.zip")
)
let feed = try await Feed(from: source)
```

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:DataSourceConfiguration>
- <doc:WorkingWithShapes>
- <doc:MigratingTo2>

### Loading Feeds

- ``Feed``
- ``FeedIndex``
- ``FeedIssue``
- ``LSError``

### Data Source Configuration

- ``DataSource``
- ``APIAuthentication``
- ``RealtimeFeedType``
- ``RealtimeError``

### GTFS Models

- ``Agency``
- ``Agencies``
- ``Route``
- ``Routes``
- ``Stop``
- ``Stops``
- ``Accessibility``
- ``Trip``
- ``Trips``
- ``Direction``
- ``BikesAllowed``
- ``StopTime``
- ``StopTimes``
- ``BoardingType``
- ``ContinuousBoarding``
- ``TimePointType``
- ``ServiceTime``
- ``ServiceDate``
- ``ServiceCalendar``
- ``ServiceCalendars``
- ``CalendarDate``
- ``ServiceExceptionType``
- ``CalendarDates``
- ``ShapePoint``
- ``Shapes``

### Cross-Platform Types

- ``LSColor``
