import Foundation
import LocomoSwift

/// Keeps the schedule of a provider in memory, and reads it again when it gets old.
actor Schedule {
    struct Snapshot: Sendable {
        let index: FeedIndex
        let timeZone: TimeZone
        /// The stops that travelers know: stations, and stops without a station.
        let stations: [Stop]
        /// What could not be read in the feed.
        let issues: [FeedIssue]
        private let platforms: [LSID: [LSID]]

        init(_ feed: Feed) {
            index = FeedIndex(feed)
            timeZone = feed.agency?.timeZone ?? .gmt
            issues = feed.issues
            stations = feed.stops.filter {
                $0.locationType == .station || ($0.parentStationID == nil && ($0.locationType ?? .stopOrPlatform) == .stopOrPlatform)
            }
            platforms = Dictionary(grouping: feed.stops.filter { $0.parentStationID != nil }) { $0.parentStationID! }
                .mapValues { $0.map(\.stopID) }
        }

        /// Trains leave from the platforms of a station, which are stops too.
        func stopIDs(of station: LSID) -> [LSID] {
            [station] + (platforms[station] ?? [])
        }
    }

    /// The schedule combined with the realtime updates.
    struct Live: Sendable {
        let snapshot: Snapshot
        let index: LiveFeedIndex
        /// `false` if the provider has no realtime updates, or does not answer.
        let hasUpdates: Bool
    }

    private let source: DataSource
    private let realtime = RealtimeManager()
    private var snapshot: Snapshot?
    private var loadedAt = Date.distantPast
    private var loading: Task<Snapshot, any Error>?
    private var live: Live?
    private var liveUntil = Date.distantPast

    init(source: DataSource) {
        self.source = source
    }

    /// The first call waits for the schedule. Later, an old schedule is still
    /// returned while the new one loads, so nobody waits for the download.
    func current() async throws -> Snapshot {
        guard let snapshot else { return try await load().value }
        if source.staticFeedNeedsRefresh(since: loadedAt) { _ = load() }
        return snapshot
    }

    /// The result is kept until the provider may have new updates. If it does not
    /// answer, it is not asked again for each request either.
    func currentLive() async throws -> Live {
        if let live, liveUntil > .now { return live }
        let snapshot = try await current()
        let updates = source.availableRealtimeFeedTypes.contains(.tripUpdates)
            ? try? await realtime.fetchTripUpdates(from: source)
            : nil
        let new = Live(snapshot: snapshot, index: snapshot.index.applying(updates ?? []), hasUpdates: updates != nil)
        live = new
        liveUntil = Date(timeIntervalSinceNow: source.realtimeCacheTTL)
        return new
    }

    /// Requests that arrive during a download share it.
    private func load() -> Task<Snapshot, any Error> {
        if let loading { return loading }
        let task = Task {
            defer { loading = nil }
            let new = Snapshot(try await Feed(from: source))
            snapshot = new
            loadedAt = .now
            return new
        }
        loading = task
        return task
    }
}
