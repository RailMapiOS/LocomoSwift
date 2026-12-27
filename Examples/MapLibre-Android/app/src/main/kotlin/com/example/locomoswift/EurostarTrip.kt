package com.example.locomoswift

import android.content.Context
import java.io.File
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import org.maplibre.android.geometry.LatLng

/** The trip read by LocomoSwift. */
data class EurostarTrip(val trainNumber: String, val line: List<LatLng>, val stations: List<Station>) {
    data class Station(val name: String, val position: LatLng)

    companion object {
        private const val SCHEDULE = "https://integration-storage.dm.eurostar.com/gtfs-prod/gtfs_static_commercial_v2.zip"

        /** Kotlin downloads the file, and Swift reads it. */
        suspend fun load(context: Context, headSign: String): EurostarTrip = withContext(Dispatchers.IO) {
            val file = File(context.cacheDir, "eurostar.zip")
            URL(SCHEDULE).openStream().use { input -> file.outputStream().use(input::copyTo) }
            parse(JSONObject(LocomoSwift.loadTrip(file.path, headSign)))
        }

        private fun parse(json: JSONObject): EurostarTrip {
            val line = json.getJSONArray("line")
            val stations = json.getJSONArray("stations")
            return EurostarTrip(
                trainNumber = json.getString("trainNumber"),
                line = List(line.length()) { i ->
                    val point = line.getJSONArray(i)
                    LatLng(latitude = point.getDouble(1), longitude = point.getDouble(0))
                },
                stations = List(stations.length()) { i ->
                    val station = stations.getJSONObject(i)
                    Station(
                        station.getString("name"),
                        LatLng(station.getDouble("latitude"), station.getDouble("longitude")),
                    )
                },
            )
        }
    }
}
