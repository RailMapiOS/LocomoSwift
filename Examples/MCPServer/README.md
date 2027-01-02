# Transit server for AI, with MCP

A small server that lets an AI look up the stops and the next departures of a network, delays included. It uses the [Model Context Protocol](https://modelcontextprotocol.io), which Claude and other assistants understand.

```bash
swift build -c release
claude mcp add transit -- "$(swift build -c release --show-bin-path)/TransitMCP" tisseo-toulouse
```

Then ask, in any language: *When is the next metro at Empalot?*

The last argument is the network: `tisseo-toulouse` (the default), `sncf-ter`, `star-rennes`, `naolib-nantes`, `ilevia-lille`, `tam-montpellier`, or `bibus-brest`. Any other `DataSource` works: add it to `Entrypoint.sources`.

| Tool | What it gives |
|---|---|
| `search_stops(name)` | The stops with this name, and their identifiers |
| `next_departures(stop_id, limit?)` | The next departures, with delays and cancellations |
| `feed_issues()` | What could not be read in the schedule |

```json
{
  "stop": "Empalot",
  "now": "2027-01-02T10:21:45+01:00",
  "isLive": true,
  "departures": [
    {
      "line": "B",
      "mode": "Subway",
      "headSign": "Ramonville",
      "destination": "Ramonville",
      "scheduled": "2027-01-02T10:22:29+01:00",
      "expected": "2027-01-02T10:22:29+01:00",
      "isCanceled": false
    }
  ]
}
```

A departure has `delayInMinutes` only if the provider has realtime information about it. In Toulouse, that is the case of buses and trams, but not of the metro.

- `Tools.swift`: the three tools, and what they return. The model reads their descriptions to know when to call them.
- `Schedule.swift`: keeps the schedule in memory, like in the [Vapor example](../VaporServer).
- `Entrypoint.swift`: the network, and the start of the server. The client starts it and talks to it through the standard input and output, so never use `print`: write logs to the standard error.

It needs Swift 6.2.3 or later, on macOS 15 or Linux. Use `-c release`: a debug build is much slower to read the schedule.
