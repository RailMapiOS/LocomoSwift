# Changelog

This project follows [Semantic Versioning](https://semver.org).
Earlier versions are described on the [releases page](https://github.com/RailMapiOS/LocomoSwift/releases).

## Unreleased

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
