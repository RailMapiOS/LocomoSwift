//
//  MapKitTests.swift
//  LocomoSwiftTests
//

#if canImport(MapKit)
import LocomoSwiftGTFS
import LocomoSwiftMapKit
import MapKit
import Testing

@Suite("MapKit")
struct MapKitTests {

    /// `X` is out of order, `ONE` has a single point, `BAD` has one usable point.
    private static func index() throws -> FeedIndex {
        FeedIndex(Feed(shapes: try Shapes(from: """
        shape_id,shape_pt_sequence,shape_pt_lat,shape_pt_lon
        X,3,45.76,4.86
        X,1,48.84,2.37
        ONE,1,48.84,2.37
        X,2,47.32,5.04
        BAD,1,48.84,2.37
        BAD,2,148.84,2.37
        """)))
    }

    @Test("A stop has a coordinate only when its position is usable")
    func stopCoordinate() throws {
        let coordinate = try #require(Stop(stopID: "A", latitude: 48.84, longitude: 2.37).coordinate)
        #expect(coordinate.latitude == 48.84)
        #expect(coordinate.longitude == 2.37)

        #expect(Stop(stopID: "B").coordinate == nil)
        #expect(Stop(stopID: "C", latitude: 48.84).coordinate == nil)
        #expect(Stop(stopID: "D", latitude: 148.84, longitude: 2.37).coordinate == nil)
    }

    @Test("Coordinates follow the travel order, without the invalid ones")
    func coordinates() throws {
        let index = try Self.index()
        #expect(index.coordinates(forShape: "X").map(\.latitude) == [48.84, 47.32, 45.76])
        #expect(index.coordinates(forShape: "X").map(\.longitude) == [2.37, 5.04, 4.86])
        #expect(index.coordinates(forShape: "BAD").count == 1)
        #expect(index.coordinates(forShape: "?").isEmpty)
    }

    @Test("A polyline keeps every point of its shape, in order")
    func polyline() throws {
        let polyline = try #require(try Self.index().polyline(forShape: "X"))
        var coordinates = [CLLocationCoordinate2D](repeating: .init(), count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        #expect(coordinates.count == 3)
        for (actual, expected) in zip(coordinates.map(\.latitude), [48.84, 47.32, 45.76]) {
            #expect(abs(actual - expected) < 1e-6)
        }
    }

    @Test("A region contains its whole shape")
    func region() throws {
        let region = try #require(try Self.index().region(forShape: "X"))
        #expect(abs(region.span.latitudeDelta - (48.84 - 45.76)) < 0.01)
        #expect(abs(region.span.longitudeDelta - (5.04 - 2.37)) < 0.01)
        #expect(abs(region.center.longitude - (5.04 + 2.37) / 2) < 0.01)
    }

    @Test("There is nothing to draw with fewer than two usable points", arguments: ["ONE", "BAD", "?"])
    func nothingToDraw(shapeID: String) throws {
        let index = try Self.index()
        #expect(index.polyline(forShape: shapeID) == nil)
        #expect(index.region(forShape: shapeID) == nil)
        if #available(iOS 17, macOS 14, tvOS 17, watchOS 10, *) {
            #expect(index.mapPolyline(forShape: shapeID) == nil)
        }
    }

    @Test("A shape gives a line for SwiftUI")
    @available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
    func mapPolyline() throws {
        #expect(try Self.index().mapPolyline(forShape: "X") != nil)
    }
}
#endif
