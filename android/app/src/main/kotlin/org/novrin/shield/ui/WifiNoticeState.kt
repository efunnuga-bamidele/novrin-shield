package org.novrin.shield.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import org.novrin.shield.wifi.OpenWifiNotice

/** The open Wi-Fi notice switch: off until the user turns it on, which asks for notifications on Android 13+. */
class WifiNoticeState(private val context: Context) {
    /** Set by [rememberWifiNoticeState]: launches Android's notification permission request. */
    var askNotifications: () -> Unit = {}

    var on by mutableStateOf(OpenWifiNotice.isOn(context))
        private set
    /** Android will not show the notice: notifications were refused, or turned off while it is on. */
    var notificationsOff by mutableStateOf(on && !OpenWifiNotice.notificationsAllowed(context))
        private set
    val supported: Boolean get() = OpenWifiNotice.supported

    fun toggle(want: Boolean) {
        if (!want) return apply(false)
        val needsAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        if (needsAsk) askNotifications() else apply(true)
    }

    fun onNotificationAnswer(granted: Boolean) {
        if (granted) apply(true) else notificationsOff = true
    }

    private fun apply(value: Boolean) {
        OpenWifiNotice.setOn(context, value)
        on = value
        notificationsOff = value && !OpenWifiNotice.notificationsAllowed(context)
    }
}

@Composable
fun rememberWifiNoticeState(): WifiNoticeState {
    val context = LocalContext.current
    val state = remember { WifiNoticeState(context.applicationContext) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission(), state::onNotificationAnswer)
    state.askNotifications = {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }
    return state
}
