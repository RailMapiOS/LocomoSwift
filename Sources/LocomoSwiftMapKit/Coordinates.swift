//
//  Coordinates.swift
//  LocomoSwiftMapKit
//

// SwiftPM cannot leave a target out on Linux and Android, so the module is empty there.
#if canImport(MapKit)
import LocomoSwiftGTFS
import MapKit

extension Stop {
    /// Where the stop is, or `nil` if the feed gives no usable position.
    public var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
    }
}

extension ShapePoint {
    /// Where the point is.
    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension FeedIndex {
    /// The coordinates of a shape, in travel order. Empty for an unknown shape.
    ///
    /// Points outside the valid range of latitudes and longitudes are left out.
    /// Other map SDKs that use `CLLocationCoordinate2D` can draw them too.
    public func coordinates(forShape id: LSID) -> [CLLocationCoordinate2D] {
        points(forShape: id).map(\.coordinate).filter(CLLocationCoordinate2DIsValid)
    }
}
#endif
