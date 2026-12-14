package org.novrin.shield.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.ui.look.NovrinTheme
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Renders the Shield screens in each state to PNG (build/outputs/roborazzi/shield-android-<state>.png)
 * for comparison with the mockups. Motion is off so frames are deterministic.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w390dp-h844dp-xxhdpi")
class ShieldScreensTest {
    private fun shot(name: String, state: RunState, selection: String? = null, fontScale: Float = 1f) =
        captureRoboImage("build/outputs/roborazzi/shield-android-$name.png") {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                NovrinTheme(motion = false) { ShieldScreen(state, Samples.wifi, {}, {}, selection) }
            }
        }

    private val done = RunState(report = Samples.mixed)

    @Test fun idle() = shot("idle", RunState())

    @Test fun running2() = shot("running-2", Samples.running(Samples.mixed, 1, resolved = false))

    @Test fun running5() = shot("running-5", Samples.running(Samples.mixed, 4, resolved = true))

    @Test fun done() = shot("done", done)

    @Test
    fun doneWifiWarning() = captureRoboImage("build/outputs/roborazzi/shield-android-done-wifi-warning.png") {
        NovrinTheme(motion = false) {
            ShieldScreen(done, Samples.wifi.copy(on = true, notificationsOff = true), {}, {}, null)
        }
    }

    @Test fun detailSheet() = shot("detail-sheet", done, CheckId.INSTALL_APPS.name)

    @Test fun settingsSheet() = shot("settings-sheet", RunState(), WIFI_NOTICE)

    @Test fun doneFont13() = shot("done-font13", done, fontScale = 1.3f)

    /** A real phone's body is about 556 dp between the system bars; this one is shorter. */
    @Test
    @Config(qualifiers = "w390dp-h700dp-xxhdpi")
    fun running8Short() = shot("running-8-short", Samples.running(Samples.mixed, 7, resolved = true))

    @Test
    @Config(qualifiers = "w800dp-h360dp-land-xxhdpi")
    fun running8Landscape() = shot("running-8-landscape", Samples.running(Samples.mixed, 7, resolved = true))

    @Test
    @Config(qualifiers = "w1280dp-h800dp-xhdpi")
    fun tablet() = shot("tablet", done, CheckId.INSTALL_APPS.name)
}
