//
//  DataSource.swift
//  LocomoSwift
//
//  Created by Jérémie Patot on 14/07/2025.
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - RealtimeFeedType

/// The type of GTFS Realtime feed available.
public enum RealtimeFeedType: Sendable, Hashable, CustomStringConvertible {
    case tripUpdates
    case vehiclePositions
    case serviceAlerts

    public var description: String {
        switch self {
        case .tripUpdates: "tripUpdates"
        case .vehiclePositions: "vehiclePositions"
        case .serviceAlerts: "serviceAlerts"
        }
    }
}

// MARK: - APIAuthentication

/// Authentication method used to access a transit data provider's API.
///
/// Many open-data providers require an API key or token to access their
/// GTFS feeds. Use this enum to configure the appropriate authentication
/// strategy for each ``DataSource``.
///
/// ```swift
/// // Some providers use a query parameter
/// let provider = DataSource(
///     identifier: "my-provider",
///     displayName: "My Provider",
///     authentication: .queryParam(name: "api_key", value: "YOUR_KEY"),
///     ...
/// )
///
/// // Some providers use a Bearer token header
/// let custom = DataSource(
///     identifier: "custom",
///     displayName: "Custom Provider",
///     authentication: .header(name: "Authorization", value: "Bearer YOUR_TOKEN"),
///     ...
/// )
/// ```
public enum APIAuthentication: Sendable {
    /// No authentication required.
    case none

    /// Append a query parameter to every request URL.
    ///
    /// - Parameters:
    ///   - name: The query parameter name (e.g. `"api_key"`).
    ///   - value: The query parameter value.
    case queryParam(name: String, value: String)

    /// Add a custom HTTP header to every request.
    ///
    /// - Parameters:
    ///   - name: The header field name (e.g. `"Authorization"`, `"X-API-Key"`).
    ///   - value: The header field value.
    case header(name: String, value: String)

    /// Apply authentication to a URL by appending a query parameter if needed.
    ///
    /// Returns the original URL unchanged for `.none` and `.header`.
    public func authenticatedURL(_ url: URL) -> URL {
        switch self {
        case .none, .header:
            return url
        case .queryParam(let name, let value):
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return url
            }
            var items = components.queryItems ?? []
            items.append(URLQueryItem(name: name, value: value))
            components.queryItems = items
            return components.url ?? url
        }
    }

    /// Apply authentication to a URLRequest by adding headers if needed.
    ///
    /// Query-param authentication is handled at the URL level, so this
    /// method only modifies the request for `.header` authentication.
    public func authenticatedRequest(_ request: URLRequest) -> URLRequest {
        switch self {
        case .none, .queryParam:
            return request
        case .header(let name, let value):
            var req = request
            req.setValue(value, forHTTPHeaderField: name)
            return req
        }
    }
}

// MARK: - DataSource

/// Complete configuration for a transit data source.
///
/// Combines GTFS Static (ZIP) and GTFS Realtime (protobuf) configuration
/// into a single entry point. Use the built-in presets or create a custom
/// source to inject your own endpoints.
///
/// ```swift
/// // Load static + RT data from a preset
/// var feed = try await Feed(from: .sncfTER)
/// let updates = try await manager.fetchTripUpdates(from: .sncfTER)
///
/// // Source with API key authentication
/// let provider = DataSource(
///     identifier: "my-provider",
///     displayName: "My Provider",
///     authentication: .header(name: "Authorization", value: "Bearer YOUR_KEY"),
///     staticFeedURL: URL(string: "https://example.com/gtfs.zip")!,
///     realtimeFeeds: [
///         .tripUpdates: URL(string: "https://example.com/trip-updates.pb")!,
///     ],
///     realtimeCacheTTL: 30
/// )
/// ```
public struct DataSource: Sendable {

    /// Unique identifier used for caching and logging.
    public let identifier: String

    /// Human-readable name for display purposes.
    public let displayName: String

    // MARK: Authentication

    /// Authentication method for API requests (static and realtime).
    ///
    /// Defaults to `.none`. Set this to `.queryParam` or `.header`
    /// when the provider requires an API key or token.
    public let authentication: APIAuthentication

    // MARK: GTFS Static

    /// URL of the GTFS static feed (ZIP archive or directory).
    public let staticFeedURL: URL?

    /// Refresh interval for the GTFS static feed.
    ///
    /// Indicates how often the ZIP is republished by the producer.
    /// Example: SNCF = 24h (daily refresh at ~5 AM), Swiss SBB = 365 days.
    public let staticRefreshInterval: TimeInterval

    // MARK: GTFS Realtime

    /// URLs of GTFS Realtime feeds indexed by feed type.
    public let realtimeFeeds: [RealtimeFeedType: URL]

    /// Time-to-live for the Realtime cache, in seconds.
    public let realtimeCacheTTL: TimeInterval

    /// Whether this source provides static GTFS data.
    public var hasStaticFeed: Bool { staticFeedURL != nil }

    /// The set of Realtime feed types available for this source.
    public var availableRealtimeFeedTypes: Set<RealtimeFeedType> {
        Set(realtimeFeeds.keys)
    }

    /// Returns whether the static feed should be refreshed since a given date.
    public func staticFeedNeedsRefresh(since lastFetch: Date) -> Bool {
        Date().timeIntervalSince(lastFetch) >= staticRefreshInterval
    }

    public init(
        identifier: String,
        displayName: String,
        authentication: APIAuthentication = .none,
        staticFeedURL: URL? = nil,
        staticRefreshInterval: TimeInterval = 86400,
        realtimeFeeds: [RealtimeFeedType: URL] = [:],
        realtimeCacheTTL: TimeInterval = 120
    ) {
        self.identifier = identifier
        self.displayName = displayName
        self.authentication = authentication
        self.staticFeedURL = staticFeedURL
        self.staticRefreshInterval = staticRefreshInterval
        self.realtimeFeeds = realtimeFeeds
        self.realtimeCacheTTL = realtimeCacheTTL
    }

    /// Returns the raw (unauthenticated) Realtime URL for the given feed type.
    ///
    /// Use ``authenticatedRequest(for:)`` or ``authenticatedRealtimeRequest(for:)``
    /// to build a fully authenticated request.
    ///
    /// - Throws: ``RealtimeError/feedTypeNotAvailable(_:)`` if the feed is not configured.
    public func url(for feedType: RealtimeFeedType) throws -> URL {
        guard let url = realtimeFeeds[feedType] else {
            throw RealtimeError.feedTypeNotAvailable(feedType)
        }
        return url
    }

    /// Returns a fully authenticated `URLRequest` for the given realtime feed type.
    ///
    /// Convenience combining ``url(for:)`` and ``authenticatedRequest(for:)``.
    ///
    /// - Throws: ``RealtimeError/feedTypeNotAvailable(_:)`` if the feed is not configured.
    public func authenticatedRealtimeRequest(for feedType: RealtimeFeedType) throws -> URLRequest {
        let url = try url(for: feedType)
        return authenticatedRequest(for: url)
    }

    /// Returns the authenticated static feed URL, if configured.
    ///
    /// - Throws: ``RealtimeError/staticFeedNotConfigured(_:)`` if no static URL is set.
    public func authenticatedStaticFeedURL() throws -> URL {
        guard let url = staticFeedURL else {
            throw RealtimeError.staticFeedNotConfigured(identifier)
        }
        return authentication.authenticatedURL(url)
    }

    /// Creates an authenticated `URLRequest` for the given URL.
    ///
    /// Applies both URL-level (query param) and request-level (header)
    /// authentication in one step.
    public func authenticatedRequest(for url: URL) -> URLRequest {
        let authenticatedURL = authentication.authenticatedURL(url)
        let request = URLRequest(url: authenticatedURL)
        return authentication.authenticatedRequest(request)
    }

    /// Returns a copy of this data source with the given authentication applied.
    ///
    /// Useful for presets that define URLs but require the user to supply
    /// their own API key at runtime.
    ///
    /// ```swift
    /// let mySBB = DataSource.sbb.withAuthentication(
    ///     .header(name: "Authorization", value: "Bearer YOUR_KEY")
    /// )
    /// let updates = try await manager.fetchTripUpdates(from: mySBB)
    /// ```
    public func withAuthentication(_ auth: APIAuthentication) -> DataSource {
        DataSource(
            identifier: identifier,
            displayName: displayName,
            authentication: auth,
            staticFeedURL: staticFeedURL,
            staticRefreshInterval: staticRefreshInterval,
            realtimeFeeds: realtimeFeeds,
            realtimeCacheTTL: realtimeCacheTTL
        )
    }
}

// MARK: - DataSource Presets

extension DataSource {
    
    /// SNCF TER — Regional Express Trains
    public static let sncfTER = DataSource(
        identifier: "sncf-ter",
        displayName: "SNCF TER",
        staticFeedURL: URL(string: "https://eu.ftp.opendatasoft.com/sncf/plandata/Export_OpenData_SNCF_GTFS_NewTripId.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-trip-updates")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-service-alerts")!,
        ],
        realtimeCacheTTL: 120
    )
    
    /// SNCF TGV — High-speed long-distance trains
    public static let sncfTGV = DataSource(
        identifier: "sncf-tgv",
        displayName: "SNCF TGV",
        staticFeedURL: URL(string: "https://eu.ftp.opendatasoft.com/sncf/plandata/Export_OpenData_SNCF_GTFS_NewTripId.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-trip-updates")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-service-alerts")!,
        ],
        realtimeCacheTTL: 120
    )
    
    /// SNCF Intercités
    public static let sncfIntercites = DataSource(
        identifier: "sncf-intercites",
        displayName: "SNCF Intercités",
        staticFeedURL: URL(string: "https://eu.ftp.opendatasoft.com/sncf/plandata/Export_OpenData_SNCF_GTFS_NewTripId.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-trip-updates")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-service-alerts")!,
        ],
        realtimeCacheTTL: 120
    )
    
    /// Breizhgo TER
    public static let breizhgoTER = DataSource(
        identifier: "breizhgo-ter",
        displayName: "Breizhgo TER",
        staticFeedURL: URL(string: "https://www.korrigo.bzh/ftp/OPENDATA/BREIZHGO_TER.gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-trip-updates")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/sncf-gtfs-rt-service-alerts")!,
        ],
        realtimeCacheTTL: 120
    )
    
    /// SBB/CFF/FFS — All public transport in Switzerland.
    ///
    /// The timetable needs no key. **The realtime feeds require one**: register at
    /// [opentransportdata.swiss](https://opentransportdata.swiss), then use
    /// ``withAuthentication(_:)`` to inject it:
    ///
    /// ```swift
    /// let mySBB = DataSource.sbb.withAuthentication(
    ///     .header(name: "Authorization", value: "Bearer YOUR_KEY")
    /// )
    /// ```
    ///
    /// The address changes with the yearly timetable; this one is for 2027, valid until December 2027.
    /// Large feed: 20 million stop times.
    public static let sbb = DataSource(
        identifier: "sbb",
        displayName: "SBB/CFF/FFS",
        staticFeedURL: URL(string: "https://data.opentransportdata.swiss/en/dataset/timetable-2027-gtfs2020/permalink"),
        staticRefreshInterval: 259_200, // 3 days: published twice a week, and realtime follows the latest version
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://api.opentransportdata.swiss/la/gtfs-rt")!,
            .serviceAlerts: URL(string: "https://api.opentransportdata.swiss/la/gtfs-sa")!,
        ],
        realtimeCacheTTL: 60 // The provider allows two requests per minute
    )

    /// TaM Montpellier — Tramway and bus.
    /// Static feed republished weekly.
    public static let tamMontpellier = DataSource(
        identifier: "tam-montpellier",
        displayName: "TaM Montpellier",
        staticFeedURL: URL(string: "https://gtfsproxy.e-tam.fr/COMMON/GTFS.zip"),
        staticRefreshInterval: 604_800, // 7 days
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://gtfsproxy.e-tam.fr/COMMON/TripUpdate.pb")!,
            .vehiclePositions: URL(string: "https://gtfsproxy.e-tam.fr/COMMON/VehiclePosition.pb")!,
            .serviceAlerts: URL(string: "https://gtfsproxy.e-tam.fr/COMMON/Alert.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Trenitalia — High-speed trains in France, and from Paris to Milan.
    /// [Open data page](https://transport.data.gouv.fr/datasets/horaires-des-trains-trenitalia-france)
    public static let trenitaliaFrance = DataSource(
        identifier: "trenitalia-fr",
        displayName: "Trenitalia France",
        staticFeedURL: URL(string: "https://thello.axelor.com/public/gtfs/gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/trenitalia-gtfs-rt")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Eurostar — International high-speed trains.
    /// [Open data page](https://transport.data.gouv.fr/datasets/eurostar-gtfs-plan-de-transport-et-temps-reel)
    public static let eurostar = DataSource(
        identifier: "eurostar",
        displayName: "Eurostar",
        staticFeedURL: URL(string: "https://integration-storage.dm.eurostar.com/gtfs-prod/gtfs_static_commercial_v2.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://integration-storage.dm.eurostar.com/gtfs-prod/gtfs_rt_v2.bin")!,
            .serviceAlerts: URL(string: "https://integration-storage.dm.eurostar.com/gtfs-prod/gtfs_rt_v2.bin")!,
        ],
        realtimeCacheTTL: 60
    )

    /// FlixBus and FlixTrain — Long-distance buses and trains, Europe.
    /// [Open data page](https://transport.data.gouv.fr/datasets/flixbus-horaires-theoriques-du-reseau-europeen-1)
    public static let flixbus = DataSource(
        identifier: "flixbus-eu",
        displayName: "FlixBus Europe",
        staticFeedURL: URL(string: "https://gtfs.gis.flix.tech/gtfs_generic_eu.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://global.api.flixbus.com/gis/v1/gtfs-rt/flavour/generic/region/eu/agency/bus_train/trip-update")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Île-de-France Mobilités — All public transport in the Paris region, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/reseau-urbain-et-interurbain-dile-de-france-mobilites)
    ///
    /// Large feed: 14 million stop times.
    public static let idfMobilites = DataSource(
        identifier: "idf-mobilites",
        displayName: "Île-de-France Mobilités",
        staticFeedURL: URL(string: "https://eu.ftp.opendatasoft.com/stif/GTFS/IDFM-gtfs.zip"),
        staticRefreshInterval: 86_400 // 24h
    )

    /// STAR — Metro and bus, Rennes, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/versions-des-horaires-theoriques-des-lignes-de-bus-et-de-metro-du-reseau-star-dans-les-formats-gtfs-et-netex-ainsi-que-les-urls-dacces-au-gtfs-rt-1)
    public static let starRennes = DataSource(
        identifier: "star-rennes",
        displayName: "STAR Rennes",
        staticFeedURL: URL(string: "https://eu.ftp.opendatasoft.com/star/gtfs/GTFS_STAR_BUS_METRO_EN_COURS.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/star-rennes-integration-gtfs-rt-trip-update")!,
            .vehiclePositions: URL(string: "https://proxy.transport.data.gouv.fr/resource/star-rennes-integration-gtfs-rt-vehicle-position")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/star-rennes-integration-gtfs-rt-alerts")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Naolib — Tramway, bus, and ferry, Nantes, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/reseau-de-transports-collectifs-naolib)
    public static let naolibNantes = DataSource(
        identifier: "naolib-nantes",
        displayName: "Naolib Nantes",
        staticFeedURL: URL(string: "https://data.nantesmetropole.fr/explore/dataset/244400404_transports_commun_naolib_nantes_metropole_gtfs/files/0cc0469a72de54ee045cb66d1a21de9e/download/"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/naolib-nantes-gtfs-rt-trip-update")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/naolib-nantes-gtfs-rt-alerts")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Tisséo — Metro, tramway, and bus, Toulouse, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/tisseo-reseau-transport-urbain-toulousain)
    public static let tisseoToulouse = DataSource(
        identifier: "tisseo-toulouse",
        displayName: "Tisséo Toulouse",
        staticFeedURL: URL(string: "https://data.toulouse-metropole.fr/explore/dataset/tisseo-gtfs/files/fc1dda89077cf37e4f7521760e0ef4e9/download/"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://api.tisseo.fr/opendata/gtfsrt/GtfsRt.pb")!,
            .serviceAlerts: URL(string: "https://api.tisseo.fr/opendata/gtfsrt/GtfsRt.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// ilévia — Metro, tramway, and bus, Lille, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/ilevia-localisation-des-arrets-bus-metro-et-tram-gtfs)
    public static let ileviaLille = DataSource(
        identifier: "ilevia-lille",
        displayName: "ilévia Lille",
        staticFeedURL: URL(string: "https://media.ilevia.fr/opendata/gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/ilevia-lille-gtfs-rt")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Lignes d'Azur — Tramway and bus, Nice, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/donnees-statiques-et-dynamiques-du-reseau-de-transport-lignes-dazur)
    public static let lignesAzurNice = DataSource(
        identifier: "lignes-azur-nice",
        displayName: "Lignes d'Azur Nice",
        staticFeedURL: URL(string: "https://chouette.enroute.mobi/api/v1/datas/OpendataRLA/gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://ara-api.enroute.mobi/rla/gtfs/trip-updates")!,
            .vehiclePositions: URL(string: "https://ara-api.enroute.mobi/rla/gtfs/vehicle-positions")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Bibus — Tramway, cable car, and bus, Brest, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/horaires-theoriques-et-temps-reel-des-bus-et-tramways-circulant-sur-le-territoire-de-brest-metropole)
    public static let bibusBrest = DataSource(
        identifier: "bibus-brest",
        displayName: "Bibus Brest",
        staticFeedURL: URL(string: "https://s3.eu-west-1.amazonaws.com/files.orchestra.ratpdev.com/networks/bibus/exports/medias.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://proxy.transport.data.gouv.fr/resource/bibus-brest-gtfs-rt-trip-update")!,
            .vehiclePositions: URL(string: "https://proxy.transport.data.gouv.fr/resource/bibus-brest-gtfs-rt-vehicle-position")!,
            .serviceAlerts: URL(string: "https://proxy.transport.data.gouv.fr/resource/bibus-brest-gtfs-rt-alerts")!,
        ],
        realtimeCacheTTL: 60
    )

    /// CTS — Tramway and bus, Strasbourg, France.
    /// [Open data page](https://transport.data.gouv.fr/datasets/donnees-theoriques-gtfs-et-temps-reel-siri-lite-du-reseau-cts)
    public static let ctsStrasbourg = DataSource(
        identifier: "cts-strasbourg",
        displayName: "CTS Strasbourg",
        staticFeedURL: URL(string: "https://opendata.cts-strasbourg.eu/google_transit.zip"),
        staticRefreshInterval: 86_400 // 24h
    )

    /// Renfe — High-speed, long-distance, and regional trains, Spain.
    /// [Open data page](https://data.renfe.com/dataset/horarios-de-alta-velocidad-larga-distancia-y-media-distancia)
    public static let renfe = DataSource(
        identifier: "renfe",
        displayName: "Renfe",
        staticFeedURL: URL(string: "https://ssl.renfe.com/gtransit/Fichero_AV_LD/google_transit.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://gtfsrt.renfe.com/trip_updates_LD.pb")!,
            .vehiclePositions: URL(string: "https://gtfsrt.renfe.com/vehicle_positions_LD.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Renfe Cercanías — Commuter trains, Spain.
    /// [Open data page](https://data.renfe.com/dataset/horarios-cercanias)
    public static let renfeCercanias = DataSource(
        identifier: "renfe-cercanias",
        displayName: "Renfe Cercanías",
        staticFeedURL: URL(string: "https://ssl.renfe.com/ftransit/Fichero_CER_FOMENTO/fomento_transit.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://gtfsrt.renfe.com/trip_updates.pb")!,
            .vehiclePositions: URL(string: "https://gtfsrt.renfe.com/vehicle_positions.pb")!,
            .serviceAlerts: URL(string: "https://gtfsrt.renfe.com/alerts.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// CP — Trains, Portugal.
    /// [Open data page](https://www.cp.pt/institucional/pt/cultura-ferroviaria/dados-abertos)
    public static let cpPortugal = DataSource(
        identifier: "cp-portugal",
        displayName: "CP Portugal",
        staticFeedURL: URL(string: "https://publico.cp.pt/gtfs/gtfs.zip"),
        staticRefreshInterval: 86_400 // 24h
    )

    /// Carris Metropolitana — Bus, Lisbon metropolitan area, Portugal.
    /// [Open data page](https://www.carrismetropolitana.pt/opendata)
    ///
    /// Large feed: 20 million stop times.
    public static let carrisMetropolitana = DataSource(
        identifier: "carris-metropolitana",
        displayName: "Carris Metropolitana",
        staticFeedURL: URL(string: "https://api.carrismetropolitana.pt/gtfs"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .vehiclePositions: URL(string: "https://api.carrismetropolitana.pt/vehicles.pb")!,
            .serviceAlerts: URL(string: "https://api.carrismetropolitana.pt/alerts.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Roma Mobilità — Metro, tramway, and bus, Rome, Italy.
    /// [Open data page](https://romamobilita.it/sistemi-e-tecnologie/open-data/)
    ///
    /// Large feed: 8 million stop times.
    public static let romaMobilita = DataSource(
        identifier: "roma-mobilita",
        displayName: "Roma Mobilità",
        staticFeedURL: URL(string: "https://romamobilita.it/sites/default/files/rome_static_gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://romamobilita.it/sites/default/files/rome_rtgtfs_trip_updates_feed.pb")!,
            .vehiclePositions: URL(string: "https://romamobilita.it/sites/default/files/rome_rtgtfs_vehicle_positions_feed.pb")!,
            .serviceAlerts: URL(string: "https://romamobilita.it/sites/default/files/rome_rtgtfs_service_alerts_feed.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// PID — Metro, tramway, bus, and trains, Prague, Czechia.
    /// [Open data page](https://pid.cz/o-systemu/opendata/)
    public static let pidPrague = DataSource(
        identifier: "pid-prague",
        displayName: "PID Prague",
        staticFeedURL: URL(string: "https://data.pid.cz/PID_GTFS.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://api.golemio.cz/v2/vehiclepositions/gtfsrt/trip_updates.pb")!,
            .vehiclePositions: URL(string: "https://api.golemio.cz/v2/vehiclepositions/gtfsrt/vehicle_positions.pb")!,
            .serviceAlerts: URL(string: "https://api.golemio.cz/v2/vehiclepositions/gtfsrt/alerts.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// VBB — All public transport in Berlin and Brandenburg, Germany.
    /// [Open data page](https://www.vbb.de/vbb-services/api-open-data/datensaetze/)
    ///
    /// Large feed: 6 million stop times.
    public static let vbbBerlin = DataSource(
        identifier: "vbb-berlin",
        displayName: "VBB Berlin-Brandenburg",
        staticFeedURL: URL(string: "https://vbb.de/vbbgtfs"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://production.gtfsrt.vbb.de/data")!,
        ],
        realtimeCacheTTL: 60
    )

    /// OVapi — All public transport in the Netherlands.
    /// [Open data page](https://gtfs.ovapi.nl/README)
    ///
    /// Large feed: 18 million stop times.
    /// The provider asks clients to identify themselves in the `User-Agent` header.
    public static let ovapiNetherlands = DataSource(
        identifier: "ovapi-nl",
        displayName: "OVapi Netherlands",
        staticFeedURL: URL(string: "https://gtfs.ovapi.nl/gtfs-nl.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://gtfs.ovapi.nl/nl/tripUpdates.pb")!,
            .vehiclePositions: URL(string: "https://gtfs.ovapi.nl/nl/vehiclePositions.pb")!,
            .serviceAlerts: URL(string: "https://gtfs.ovapi.nl/nl/alerts.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Entur — All public transport in Norway.
    /// [Open data page](https://developer.entur.org/stops-and-timetable-data)
    ///
    /// Large feed: 10 million stop times and 37 million shape points.
    public static let enturNorway = DataSource(
        identifier: "entur-norway",
        displayName: "Entur Norway",
        staticFeedURL: URL(string: "https://storage.googleapis.com/marduk-production/outbound/gtfs/rb_norway-aggregated-gtfs.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://api.entur.io/realtime/v1/gtfs-rt/trip-updates")!,
            .vehiclePositions: URL(string: "https://api.entur.io/realtime/v1/gtfs-rt/vehicle-positions")!,
            .serviceAlerts: URL(string: "https://api.entur.io/realtime/v1/gtfs-rt/alerts")!,
        ],
        realtimeCacheTTL: 60
    )

    /// HSL — Metro, tramway, bus, train, and ferry, Helsinki, Finland.
    /// [Open data page](https://www.hsl.fi/en/hsl/open-data)
    ///
    /// Large feed: 11 million stop times.
    public static let hslHelsinki = DataSource(
        identifier: "hsl-helsinki",
        displayName: "HSL Helsinki",
        staticFeedURL: URL(string: "https://dev.hsl.fi/gtfs/hsl.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://realtime.hsl.fi/realtime/trip-updates/v2/hsl")!,
            .vehiclePositions: URL(string: "https://realtime.hsl.fi/realtime/vehicle-positions/v2/hsl")!,
            .serviceAlerts: URL(string: "https://realtime.hsl.fi/realtime/service-alerts/v2/hsl")!,
        ],
        realtimeCacheTTL: 60
    )

    /// MBTA — Subway, bus, commuter rail, and ferry, Boston, United States.
    /// [Open data page](https://www.mbta.com/developers)
    public static let mbtaBoston = DataSource(
        identifier: "mbta-boston",
        displayName: "MBTA Boston",
        staticFeedURL: URL(string: "https://cdn.mbta.com/MBTA_GTFS.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://cdn.mbta.com/realtime/TripUpdates.pb")!,
            .vehiclePositions: URL(string: "https://cdn.mbta.com/realtime/VehiclePositions.pb")!,
            .serviceAlerts: URL(string: "https://cdn.mbta.com/realtime/Alerts.pb")!,
        ],
        realtimeCacheTTL: 60
    )

    /// Translink — Train, bus, tramway, and ferry, Brisbane and South East Queensland, Australia.
    /// [Open data page](https://translink.com.au/about-translink/open-data)
    ///
    /// Large feed: 5 million stop times.
    public static let translinkQueensland = DataSource(
        identifier: "translink-seq",
        displayName: "Translink South East Queensland",
        staticFeedURL: URL(string: "https://gtfsrt.api.translink.com.au/GTFS/SEQ_GTFS.zip"),
        staticRefreshInterval: 86_400, // 24h
        realtimeFeeds: [
            .tripUpdates: URL(string: "https://gtfsrt.api.translink.com.au/api/realtime/SEQ/TripUpdates")!,
            .vehiclePositions: URL(string: "https://gtfsrt.api.translink.com.au/api/realtime/SEQ/VehiclePositions")!,
            .serviceAlerts: URL(string: "https://gtfsrt.api.translink.com.au/api/realtime/SEQ/Alerts")!,
        ],
        realtimeCacheTTL: 60
    )
}
