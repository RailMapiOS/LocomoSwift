package com.example.locomoswift

/** The functions written in Swift, in `swift/Sources/TripNative/Bridge.swift`. */
object LocomoSwift {
    init {
        System.loadLibrary("TripNative")
    }

    /** Reads a GTFS ZIP, and returns a trip to the given station as JSON. */
    external fun loadTrip(path: String, headSign: String): String
}
