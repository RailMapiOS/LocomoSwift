//
//  Feed+DataSource.swift
//  LocomoSwift
//
//  Created by Jérémie Patot on 14/07/2025.
//

import Foundation

// MARK: - Feed initialization from DataSource

extension Feed {

    /// Initializes a Feed from a DataSource that provides a static GTFS feed.
    ///
    /// Authentication is applied automatically based on the source's
    /// ``DataSource/authentication`` configuration.
    ///
    /// ```swift
    /// let feed = try await Feed(from: .sncfTER)
    /// ```
    ///
    /// Damaged or incomplete feeds are loaded as far as possible, see
    /// ``Feed/issues`` and ``Feed/LoadingMode``.
    ///
    /// - Throws: ``RealtimeError/staticFeedNotConfigured(_:)`` if the source has no `staticFeedURL`.
    public init(from source: DataSource, keepFiles: Bool = false, mode: LoadingMode = .lenient) async throws {
        guard let url = source.staticFeedURL, !url.isFileURL else {
            try await self.init(contentsOfURL: source.authenticatedStaticFeedURL(), keepFiles: keepFiles, mode: mode)
            return
        }
        self = try await Self.download(source.authenticatedRequest(for: url), keepFiles: keepFiles, mode: mode)
    }
}
