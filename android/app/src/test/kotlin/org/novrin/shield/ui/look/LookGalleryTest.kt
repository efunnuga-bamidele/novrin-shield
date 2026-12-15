package org.novrin.shield.ui.look

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Renders every ui/look component in each state to PNG (build/outputs/roborazzi/shield-android-kit-*.png)
 * for comparison with the mockups. Motion is off so frames are deterministic (the reduced-motion path).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w390dp-h844dp-xxhdpi")
class LookGalleryTest {
    private fun shot(name: String, content: @Composable () -> Unit) =
        captureRoboImage("build/outputs/roborazzi/shield-android-kit-$name.png") {
            NovrinTheme(motion = false) { content() }
        }

    /** The mockup's done screen rows (shield-phone-done.png), built from kit parts. */
    private val rows = listOf(
        Triple(ShieldEmblem.ScreenLock, "Screen lock", "PIN · 30 s" to DotStatus.Ok),
        Triple(ShieldEmblem.SecurityUpdates, "Security updates", "1 update waiting" to DotStatus.Attention),
        Triple(ShieldEmblem.DeveloperOptions, "Developer options", "Turned on" to DotStatus.Attention),
        Triple(ShieldEmblem.AppInstallers, "Apps that install apps", "2 apps allowed" to DotStatus.Attention),
        Triple(ShieldEmblem.AccessibilityAdmin, "Accessibility & admin", "Nothing unusual" to DotStatus.Ok),
        Triple(ShieldEmblem.SensitivePermissions, "Sensitive permissions", "Location: 3 apps" to DotStatus.Attention),
        Triple(ShieldEmblem.PrivateDns, "Private DNS", "Couldn't check" to DotStatus.Unknown),
        Triple(ShieldEmblem.OpenWifiNotice, "Open Wi-Fi notice", "Waiting" to DotStatus.Waiting),
    )

    @Test
    fun surfaces() = shot("surfaces") {
        Backdrop(Modifier.size(390.dp, 844.dp)) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(NovrinSpace.TileGap)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Emblem(ShieldEmblem.App, size = 28.dp)
                    Spacer(Modifier.width(10.dp))
                    Text("Novrin Shield", style = NovrinType.AppBar)
                }
                GlassCard(Modifier.fillMaxWidth(), radius = NovrinRadii.Summary, contentPadding = PaddingValues(16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        ScoreRing(60, "Fair")
                        Spacer(Modifier.width(16.dp))
                        Column {
                            Text("Check-up done", style = NovrinType.TileLabel)
                            Text("Fair", style = NovrinType.Grade.copy(color = scoreColor(good = false)))
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                StatusDot(DotStatus.Attention, size = 6.dp)
                                Spacer(Modifier.width(8.dp))
                                Text("4 need attention", style = NovrinType.Caption.copy(color = NovrinColors.Text2))
                            }
                        }
                    }
                }
                for ((emblem, title, result) in rows) {
                    GlassCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = 10.dp, vertical = 10.dp), onClick = {}) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Emblem(emblem, size = 28.dp, saturation = if (result.second == DotStatus.Waiting) .45f else 1f)
                            Spacer(Modifier.width(12.dp))
                            Text(title, Modifier.weight(1f), style = NovrinType.TileLabel.copy(color = NovrinColors.Text))
                            Text(result.first, style = NovrinType.Caption.copy(color = NovrinColors.Text2))
                            Spacer(Modifier.width(8.dp))
                            StatusDot(result.second)
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    for (s in DotStatus.entries) StatusDot(s)
                    for (s in DotStatus.entries) StatusDot(s, size = 12.dp)
                    NovrinSwitch(true, {})
                    NovrinSwitch(false, {})
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    ScoreRing(92, "Good")
                    ScoreRing(35, "Low", size = 64.dp)
                }
            }
        }
    }

    @Test
    fun buttons() = shot("buttons") {
        Backdrop {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row {
                    RoundActionButton("Check", ActionMode.Idle, {})
                    RoundActionButton("Stop", ActionMode.Running, {}, progress = 3 / 8f)
                }
                Row {
                    RoundActionButton("Check again", ActionMode.Done, {})
                    RoundActionButton("Check again", ActionMode.Connected, {}, progress = 1f)
                }
            }
        }
    }

    @Test
    fun emblems() = shot("emblems") {
        Backdrop {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Emblem(ShieldEmblem.App, size = 184.dp)
                val checks = ShieldEmblem.entries.drop(1)
                for (chunk in checks.chunked(4)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        for (e in chunk) Emblem(e, size = 64.dp)
                    }
                }
                for (chunk in ShieldEmblem.entries.chunked(5)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        for (e in chunk) Emblem(e, size = 40.dp)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (e in ShieldEmblem.entries) Emblem(e, size = 28.dp, saturation = .45f)
                }
                Emblem(ShieldEmblem.ScreenLock, size = 108.dp)
            }
        }
    }
}
