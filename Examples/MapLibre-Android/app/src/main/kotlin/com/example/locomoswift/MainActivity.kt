package com.example.locomoswift

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { MaterialTheme { Surface(Modifier.fillMaxSize()) { TripScreen() } } }
    }
}

private sealed interface Phase {
    data object Loading : Phase
    data class Loaded(val trip: EurostarTrip) : Phase
    data class Failed(val message: String) : Phase
}

@Composable
private fun TripScreen() {
    val context = LocalContext.current
    var phase by remember { mutableStateOf<Phase>(Phase.Loading) }

    if (phase is Phase.Loading) {
        LaunchedEffect(Unit) {
            phase = try {
                Phase.Loaded(EurostarTrip.load(context, headSign = "Dortmund Hbf"))
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Phase.Failed(error.localizedMessage ?: error.toString())
            }
        }
    }

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        when (val current = phase) {
            Phase.Loading -> Message("Loading the Eurostar schedule…") { CircularProgressIndicator() }
            is Phase.Failed -> Message(current.message) {
                Button(onClick = { phase = Phase.Loading }) { Text("Try again") }
            }
            is Phase.Loaded -> {
                TripMap(current.trip, Modifier.fillMaxSize())
                Summary(current.trip, Modifier.align(Alignment.BottomCenter))
            }
        }
    }
}

@Composable
private fun Message(text: String, content: @Composable () -> Unit) {
    Column(
        Modifier.padding(32.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        content()
        Text(text, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Summary(trip: EurostarTrip, modifier: Modifier) {
    // The bottom padding keeps the logo and the credits of the map visible.
    Card(
        modifier.navigationBarsPadding().padding(start = 16.dp, end = 16.dp, bottom = 40.dp).fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                "${trip.stations.firstOrNull()?.name ?: "?"} → ${trip.stations.lastOrNull()?.name ?: "?"}",
                style = MaterialTheme.typography.titleMedium,
            )
            Text(
                "Train ${trip.trainNumber} · ${trip.stations.size} stations · ${trip.line.size} points",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
