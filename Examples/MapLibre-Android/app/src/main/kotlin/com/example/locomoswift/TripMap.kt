package com.example.locomoswift

import android.graphics.Color
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression.get
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory.*
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.LineString
import org.maplibre.geojson.Point

private const val STYLE = "https://tiles.openfreemap.org/styles/liberty"
private val BLUE = Color.rgb(0, 122, 255)

/** The trip on an OpenFreeMap base map, with the same layers as the iOS example. */
@Composable
fun TripMap(trip: EurostarTrip, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val margins = with(LocalDensity.current) {
        listOf(40.dp, 60.dp, 110.dp, 180.dp).map { it.roundToPx() } // left, top, right, bottom
    }
    // The map goes under the navigation bar, but its logo and credits must stay above.
    val barHeight = WindowInsets.navigationBars.getBottom(LocalDensity.current)
    val mapView = remember {
        MapLibre.getInstance(context)
        MapView(context).apply { onCreate(null) }
    }

    // MapView is not a Compose component: it has to be told about the lifecycle.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, mapView) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> mapView.onStart()
                Lifecycle.Event.ON_RESUME -> mapView.onResume()
                Lifecycle.Event.ON_PAUSE -> mapView.onPause()
                Lifecycle.Event.ON_STOP -> mapView.onStop()
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            mapView.onDestroy()
        }
    }

    AndroidView(
        modifier = modifier,
        update = { view ->
            view.getMapAsync { map ->
                with(map.uiSettings) {
                    val margin = margins.first() / 4
                    setLogoMargins(margin, 0, 0, barHeight + margin)
                    setAttributionMargins(margins.first() * 5 / 2, 0, 0, barHeight + margin) // right of the logo
                }
            }
        },
        factory = {
            mapView.apply {
                getMapAsync { map ->
                    map.setStyle(style(trip))
                    val bounds = LatLngBounds.Builder().includes(trip.line).build()
                    val (left, top, right, bottom) = margins
                    map.moveCamera(CameraUpdateFactory.newLatLngBounds(bounds, left, top, right, bottom))
                }
            }
        },
    )
}

private fun style(trip: EurostarTrip): Style.Builder {
    val stations = trip.stations.map { station ->
        Feature.fromGeometry(station.position.toPoint()).apply { addStringProperty("name", station.name) }
    }
    return Style.Builder().fromUri(STYLE)
        .withSource(GeoJsonSource("line", LineString.fromLngLats(trip.line.map { it.toPoint() })))
        .withSource(GeoJsonSource("stations", FeatureCollection.fromFeatures(stations)))
        .withLayer(line("line-casing", Color.WHITE, 8f))
        .withLayer(line("line", BLUE, 4f))
        .withLayer(
            CircleLayer("station-dots", "stations").withProperties(
                circleRadius(5f), circleColor(Color.WHITE), circleStrokeWidth(2f), circleStrokeColor(BLUE),
            ),
        )
        .withLayer(
            SymbolLayer("station-names", "stations").withProperties(
                textField(get("name")), textFont(arrayOf("Noto Sans Bold")), textSize(13f),
                textColor(Color.BLACK), textHaloColor(Color.WHITE), textHaloWidth(2f),
                textAnchor(Property.TEXT_ANCHOR_LEFT), textOffset(arrayOf(0.8f, 0f)),
            ),
        )
}

private fun line(id: String, color: Int, width: Float) = LineLayer(id, "line").withProperties(
    lineColor(color), lineWidth(width), lineCap(Property.LINE_CAP_ROUND), lineJoin(Property.LINE_JOIN_ROUND),
)

private fun LatLng.toPoint() = Point.fromLngLat(longitude, latitude)
