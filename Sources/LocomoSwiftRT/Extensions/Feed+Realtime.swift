//
//  Feed+Realtime.swift
//  LocomoSwift
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import LocomoSwiftGTFS

extension Feed {

    /// Creates a realtime manager for this feed, with the default decoder
    /// and `URLSession.shared` networking.
    public func createRealtimeManager() -> RealtimeManager {
        RealtimeManager()
    }
}
