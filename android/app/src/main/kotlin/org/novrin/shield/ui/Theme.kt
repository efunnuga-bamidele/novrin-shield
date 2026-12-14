package org.novrin.shield.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import org.novrin.shield.checkup.Band
import org.novrin.shield.checkup.Status

// Novrin's accent (#3554d1, the Novrin Store listing colour) with its tonal partners. No dynamic
// (wallpaper) colour: the app looks the same as the rest of Novrin on every phone.
private val Light = lightColorScheme(
    primary = Color(0xFF3554D1),
    onPrimary = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFFDDE1FF),
    onPrimaryContainer = Color(0xFF001257),
    secondary = Color(0xFF595D72),
    onSecondary = Color(0xFFFFFFFF),
    secondaryContainer = Color(0xFFDEE1F9),
    onSecondaryContainer = Color(0xFF161B2C),
)

private val Dark = darkColorScheme(
    primary = Color(0xFFB9C3FF),
    onPrimary = Color(0xFF00228A),
    primaryContainer = Color(0xFF1B3BB8),
    onPrimaryContainer = Color(0xFFDDE1FF),
    secondary = Color(0xFFC2C5DD),
    onSecondary = Color(0xFF2B3042),
    secondaryContainer = Color(0xFF424659),
    onSecondaryContainer = Color(0xFFDEE1F9),
)

@Composable
fun NovrinShieldTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Dark else Light, content = content)
}

@Composable
fun statusColor(status: Status): Color {
    val dark = isSystemInDarkTheme()
    return when (status) {
        Status.OK -> if (dark) Color(0xFF7DD8A5) else Color(0xFF1B7F4C)
        Status.ATTENTION -> if (dark) Color(0xFFFFB68F) else Color(0xFFB3470F)
        Status.UNKNOWN -> MaterialTheme.colorScheme.outline
    }
}

@Composable
fun bandColor(band: Band): Color = statusColor(
    when (band) {
        Band.GOOD -> Status.OK
        Band.FAIR, Band.NEEDS_ATTENTION -> Status.ATTENTION
    },
)
