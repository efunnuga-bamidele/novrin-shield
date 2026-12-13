package org.novrin.shield

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.checkup.Report
import org.novrin.shield.facts.DeviceFactsReader
import org.novrin.shield.ui.NovrinShieldTheme
import org.novrin.shield.ui.ShieldApp
import org.novrin.shield.ui.WIFI_NOTICE
import org.novrin.shield.wifi.OpenWifiNotice

class MainActivity : ComponentActivity() {
    companion object {
        /** Which page to open: a CheckId name, or [SHOW_WIFI_NOTICE] (the notice's tap when Novrin VPN is not installed). */
        const val EXTRA_SHOW = "org.novrin.shield.extra.SHOW"
        const val SHOW_WIFI_NOTICE = WIFI_NOTICE
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // A force stop drops the notice's registration; opening the app re-arms it.
        OpenWifiNotice.rearm(applicationContext)
        val reader = DeviceFactsReader(applicationContext)
        val initialSelection = intent.getStringExtra(EXTRA_SHOW)
        setContent {
            NovrinShieldTheme {
                var report by remember { mutableStateOf<Report?>(null) }
                var checking by remember { mutableStateOf(true) }
                var runs by remember { mutableIntStateOf(0) }
                LaunchedEffect(runs) {
                    checking = true
                    report = withContext(Dispatchers.Default) { Checkup.run(reader.read()) }
                    checking = false
                }
                ShieldApp(report, checking, onRecheck = { runs++ }, initialSelection = initialSelection)
            }
        }
    }
}
