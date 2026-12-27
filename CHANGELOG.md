# Changelog

This project follows [Semantic Versioning](https://semver.org).
Earlier versions are described on the [releases page](https://github.com/RailMapiOS/LocomoSwift/releases).

## 1.5.1 (unreleased)

### Added

- 23 presets that need no key. France: Trenitalia, Île-de-France Mobilités, Rennes, Nantes, Toulouse, Lille, Nice, Brest, and Strasbourg. Europe: Eurostar, FlixBus, Renfe, Renfe Cercanías, CP, Carris Metropolitana, Rome, Prague, Berlin-Brandenburg, the Netherlands, Norway, and Helsinki. Elsewhere: Boston and South East Queensland.

### Fixed

- The SBB preset points to the provider's current addresses. The previous ones no longer exist. Its key is now sent as `.header(name: "Authorization", value: "Bearer YOUR_KEY")`, and only the realtime feeds need it.

## 1.5.0 (unreleased)

### Added

- Incomplete and damaged feeds load as far as possible, and `Feed.issues` lists what was missing or unreadable, with the file, line, and column. Feeds with missing files, malformed rows, or invalid values used to fail entirely.
- `Feed(contentsOfURL:mode:)` and `Feed(from:mode:)`: pass `.strict` to fail at the first problem.
- Files that are not in UTF-8 are converted. In a ZIP file, they used to be ignored silently.
- Feed addresses no longer need to end in `.zip`, and file names may be capitalized.
- `Feed(agencies:)`, which replaces the misspelled `Feed(agencices:)`.

### Changed

- **Check when upgrading:** loading a feed no longer throws when a file is missing or a row is invalid. Check `feed.issues`, or use the strict mode.
- The strict mode, and the initializers that read a single file, reject a row without its identifier. It used to be loaded with an empty one.
- An address that is not a file is always read as a ZIP file.
- Loading a feed no longer prints to the console.

### Fixed

- `Feed(from:)` sends the key of a source that uses `.header` authentication. Only realtime requests used to carry it. The key is not passed on when the provider redirects to another server.
- A file altered inside a ZIP archive is detected by its checksum. It used to be read as if it were valid.
- A folder and a ZIP file with the same contents now load the same way.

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
