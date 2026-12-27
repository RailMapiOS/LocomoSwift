# MapLibre on iOS

An app that reads the Eurostar schedule with LocomoSwift, and draws a train from Paris to Dortmund with [MapLibre](https://maplibre.org).

- `EurostarTrip.swift`: the train, its shape, and its stations. `LocomoSwiftMapKit` gives the coordinates in the type that MapLibre takes.
- `TripMap.swift`: the map.
- `TripScreen.swift`: loading, errors, and the summary.

Open `MapLibreExample.xcodeproj` in Xcode and run it on iOS 18 or later. It uses the LocomoSwift of this repository. In your own app, add the package by its URL.

Base map: [OpenFreeMap](https://openfreemap.org), © OpenMapTiles, data from OpenStreetMap.
