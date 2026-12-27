# ``LocomoSwiftMapKit``

Put the stops and shapes of a GTFS feed on a MapKit map.

## Overview

**LocomoSwiftMapKit** converts the data of `LocomoSwiftGTFS` to MapKit types. It draws nothing by itself: colors, selection, and camera stay in your app.

Create one `FeedIndex` and keep it. It finds the points of a shape without reading the whole feed again.

### SwiftUI

`MapPolyline` requires iOS 17, macOS 14, tvOS 17, or watchOS 10.

```swift
import LocomoSwiftGTFS
import LocomoSwiftMapKit
import MapKit
import SwiftUI

struct TripMap: View {
    let index: FeedIndex
    let trip: Trip

    var body: some View {
        Map {
            if let shapeID = trip.shapeID, let line = index.mapPolyline(forShape: shapeID) {
                line.stroke(.blue, lineWidth: 4)
            }
            ForEach(index.stopTimes(forTrip: trip.tripID), id: \.stopSequenceNumber) { stopTime in
                if let stop = index.stop(stopTime.stopID), let coordinate = stop.coordinate {
                    Marker(stop.name ?? stop.stopID, coordinate: coordinate)
                }
            }
        }
    }
}
```

### MKMapView

```swift
if let polyline = index.polyline(forShape: "S1") {
    mapView.addOverlay(polyline)
}
if let region = index.region(forShape: "S1") {
    mapView.setRegion(region, animated: true)
}
```

An overlay is visible only if the map's delegate returns a renderer for it, such as an `MKPolylineRenderer`.

### Feeds without shapes

`shapes.txt` is optional, and many railways do not publish it. The functions that take a shape then return `nil`. To draw straight lines between the stops instead:

```swift
let coordinates = index.stopTimes(forTrip: trip.tripID)
    .compactMap { index.stop($0.stopID)?.coordinate }
let polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
```

### Linux and Android

MapKit exists only on Apple platforms. Elsewhere this module builds, but is empty. The `LocomoSwift` module does not include it, so import it by name.

## Topics

### Positions

- ``LocomoSwiftGTFS/Stop/coordinate``
- ``LocomoSwiftGTFS/ShapePoint/coordinate``
- ``LocomoSwiftGTFS/FeedIndex/coordinates(forShape:)``

### Shapes

- ``LocomoSwiftGTFS/FeedIndex/mapPolyline(forShape:)``
- ``LocomoSwiftGTFS/FeedIndex/polyline(forShape:)``
- ``LocomoSwiftGTFS/FeedIndex/region(forShape:)``
