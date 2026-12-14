package org.novrin.shield

import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import org.novrin.shield.facts.DeviceFactsReader
import org.novrin.shield.ui.NovrinShieldTheme
import org.novrin.shield.ui.ShieldApp
import org.novrin.shield.ui.WIFI_NOTICE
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
        // The last report survives a rotation or other configuration change; Re-check stays manual.
        if (checkup.report == null) checkup.run(reader)
        val initialSelection = intent.getStringExtra(EXTRA_SHOW)
        setContent {
            NovrinShieldTheme {
                ShieldApp(checkup.report, checkup.checking, onRecheck = { checkup.run(reader) }, initialSelection = initialSelection)
            }
        }
    }
}
