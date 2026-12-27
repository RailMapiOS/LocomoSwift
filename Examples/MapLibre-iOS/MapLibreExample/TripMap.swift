import MapLibre
import MapLibreSwiftDSL
import MapLibreSwiftUI
import SwiftUI

/// The trip on an OpenFreeMap base map, which is free and needs no key.
struct TripMap: View {
    private static let styleURL = URL(string: "https://tiles.openfreemap.org/styles/liberty")!

    let trip: EurostarTrip
    @State private var camera: MapViewCamera

    init(trip: EurostarTrip) {
        self.trip = trip
        _camera = State(initialValue: .boundingBox(
            MLNPolylineFeature(coordinates: trip.line).overlayBounds,
            edgePadding: UIEdgeInsets(top: 60, left: 40, bottom: 180, right: 110),
            animated: false
        ))
    }

    var body: some View {
        MapView(styleURL: Self.styleURL, camera: $camera) {
            // A source holds the data, and a layer tells how to draw it. Two layers
            // share the line: its white outline, then the line itself.
            let line = ShapeSource(identifier: "line") {
                MLNPolylineFeature(coordinates: trip.line)
            }
            LineStyleLayer(identifier: "line-casing", source: line)
                .lineCap(.round)
                .lineJoin(.round)
                .lineColor(.white)
                .lineWidth(8)
            LineStyleLayer(identifier: "line", source: line)
                .lineCap(.round)
                .lineJoin(.round)
                .lineColor(.systemBlue)
                .lineWidth(4)

            let stations = ShapeSource(identifier: "stations") {
                trip.stations.map { station in
                    MLNPointFeature(coordinate: station.coordinate) { $0.attributes["name"] = station.name }
                }
            }
            CircleStyleLayer(identifier: "station-dots", source: stations)
                .radius(5)
                .color(.white)
                .strokeWidth(2)
                .strokeColor(.systemBlue)
            SymbolStyleLayer(identifier: "station-names", source: stations)
                .text(featurePropertyNamed: "name")
                .textFontNames(["Noto Sans Bold"]) // a font of the style, or nothing shows
                .textFontSize(13)
                .textColor(.black)
                .textHaloColor(.white)
                .textHaloWidth(2)
                .textAnchor("left")
                .textOffset(CGVector(dx: 0.8, dy: 0))
        }
    }
}
