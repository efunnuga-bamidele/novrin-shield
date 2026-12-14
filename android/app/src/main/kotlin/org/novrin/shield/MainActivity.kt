package org.novrin.shield

import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import org.novrin.shield.facts.DeviceFactsReader
import org.novrin.shield.ui.ShieldApp
import org.novrin.shield.ui.WIFI_NOTICE
import org.novrin.shield.ui.look.LocalMotion
import org.novrin.shield.ui.look.NovrinTheme
import org.novrin.shield.wifi.OpenWifiNotice

class MainActivity : ComponentActivity() {
    private val checkup: CheckupViewModel by viewModels()

    companion object {
        /** Which page to open: a CheckId name, or [SHOW_WIFI_NOTICE] (the notice's tap when Novrin VPN is not installed). */
        const val EXTRA_SHOW = "org.novrin.shield.extra.SHOW"
        const val SHOW_WIFI_NOTICE = WIFI_NOTICE
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        // A force stop drops the notice's registration; opening the app re-arms it.
        OpenWifiNotice.rearm(applicationContext)
        val reader = DeviceFactsReader(applicationContext)
        val initialSelection = intent.getStringExtra(EXTRA_SHOW)
        setContent {
            NovrinTheme {
                val motion = LocalMotion.current
                ShieldApp(
                    checkup.state,
                    onCheck = { checkup.run({ reader.read() }, motion) },
                    onStop = checkup::stop,
                    initialSelection = initialSelection,
                )
            }
        }
    }
}
