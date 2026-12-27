# MapLibre on Android

A Kotlin app that reads the Eurostar schedule with LocomoSwift, and draws a train from Paris to Dortmund with [MapLibre](https://maplibre.org).

```
Kotlin downloads the ZIP → Swift (LocomoSwift) reads it → JSON → Kotlin draws it with MapLibre
```

- `swift/`: the Swift part. `Bridge.swift` has the function that Kotlin calls through JNI.
- `app/src/main/kotlin/`: `LocomoSwift.kt` (the Swift function, seen from Kotlin), `EurostarTrip.kt` (the data), `TripMap.kt` (the map), and `MainActivity.kt` (the screen).
- `build-swift.sh`: builds the Swift part. Gradle runs it.

## Run it

You need:

- Swift 6.4 or later from [swift.org](https://swift.org/install), and the [Swift SDK for Android](https://swift.org/documentation/articles/swift-sdk-for-android-getting-started.html) of the same version. The Swift of Xcode does not work.
- The Android SDK with the NDK r30, and a JDK 17 or later.
- An arm64 phone or emulator with Android 9 or later.

```bash
ANDROID_HOME=~/Library/Android/sdk ./gradlew installDebug
```

If `swift` is not the one from swift.org, set `SWIFT` to its path.

The Swift library takes about 55 MB, most of it for Foundation and its language data.

Base map: [OpenFreeMap](https://openfreemap.org), © OpenMapTiles, data from OpenStreetMap.
