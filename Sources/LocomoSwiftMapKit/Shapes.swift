//
//  Shapes.swift
//  LocomoSwiftMapKit
//

#if canImport(MapKit)
import LocomoSwiftGTFS
import MapKit
import SwiftUI

extension FeedIndex {
    /// The line of a shape, for `MKMapView.addOverlay(_:)`.
    ///
    /// - Returns: `nil` if the shape is unknown or has fewer than two points.
    public func polyline(forShape id: LSID) -> MKPolyline? {
        let coordinates = coordinates(forShape: id)
        guard coordinates.count >= 2 else { return nil }
        return MKPolyline(coordinates: coordinates, count: coordinates.count)
    }

    /// The line of a shape, for the content of a SwiftUI `Map`.
    ///
    /// - Returns: `nil` if the shape is unknown or has fewer than two points.
    @available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
    public func mapPolyline(forShape id: LSID) -> MapPolyline? {
        polyline(forShape: id).map { MapPolyline($0) }
    }

    /// The smallest region that shows a whole shape, without any margin.
    ///
    /// - Returns: `nil` if the shape is unknown or has fewer than two points.
    public func region(forShape id: LSID) -> MKCoordinateRegion? {
        polyline(forShape: id).map { MKCoordinateRegion($0.boundingMapRect) }
    }
}
#endif
