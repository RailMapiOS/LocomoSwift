# Departure server with Vapor

A small server that gives the next departures of a station, delays included. It uses the SNCF regional trains, and any other `DataSource` works.

```bash
swift run -c release App serve
```

```bash
curl 'http://127.0.0.1:8080/stops?name=rennes'
curl 'http://127.0.0.1:8080/stops/StopArea:OCE87471003/departures?limit=3'
```

```json
{
  "stop": "Rennes",
  "isLive": true,
  "departures": [
    {
      "headSign": "8072",
      "destination": "Paris Montparnasse Hall 1 - 2",
      "scheduled": "2026-12-28T04:33:00Z",
      "expected": "2026-12-28T04:33:00Z",
      "delayInMinutes": 0,
      "isCanceled": false
    }
  ]
}
```

- `Schedule.swift`: keeps the schedule in memory. Requests share one download, and an old schedule is still used while the new one loads.
- `routes.swift`: the two addresses, and what they return. If the provider does not send its realtime updates, the server gives the times of the schedule, and `isLive` is `false`.
- `entrypoint.swift`: the provider, and the start of the server.

It needs Swift 6.2 or later, on macOS or Linux. Run it with `-c release`: a debug build takes about a second for each request, instead of about 20 milliseconds.
