# Contributing to LocomoSwift

Bug reports, provider presets, and pull requests are welcome.

## Reporting a feed that fails to load

Open an issue with the feed's public URL, the error, and if possible the few lines of the file that cause it. Leave API keys out.

## Making a change

1. Fork the repository and create a branch.
2. Make the change, with a test that fails without it.
3. Run `swift test`. CI runs the same tests on macOS and on Linux (x86_64 and ARM64).
4. Add a line under *Unreleased* in [CHANGELOG.md](CHANGELOG.md) if users will notice the change.
5. Open a pull request against `main`.

Swift 6.2 or later is required. Tests must not depend on the network: use the fixtures in `Tests/LocomoSwiftTests/Resources`.

## Adding a provider preset

Add a `static let` to the `DataSource` extension in [`DataSource.swift`](Sources/LocomoSwiftGTFS/DataSource.swift):

```swift
extension DataSource {
    /// My Transit Provider — City, Country.
    public static let myProvider = DataSource(
        identifier: "my-provider",
        displayName: "My Transit Provider",
        staticFeedURL: URL(string: "https://example.com/gtfs.zip"),
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://example.com/trip-updates.pb")!,
        ]
    )
}
```

Before opening the pull request:

- Link the provider's open data page, so the URLs can be checked.
- Load the feed once with `try await Feed(from: .myProvider)`.
- If the provider needs an API key, say so in the documentation comment and leave the key out.
- Add the preset to the table in the README.
