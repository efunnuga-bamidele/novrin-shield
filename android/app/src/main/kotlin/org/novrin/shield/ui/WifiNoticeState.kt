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
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import org.novrin.shield.intents.openAppNotificationSettings
import org.novrin.shield.wifi.OpenWifiNotice

/** The open Wi-Fi notice switch: off until the user turns it on, which asks for notifications on Android 13+. */
class WifiNoticeState(private val context: Context) {
    /** Set by [rememberWifiNoticeState]: launches Android's notification permission request. */
    var askNotifications: () -> Unit = {}

    private var model by mutableStateOf(
        WifiNoticeModel(on = false, notificationsOff = false).let {
            val on = OpenWifiNotice.isOn(context)
            it.applied(on, OpenWifiNotice.notificationsAllowed(context))
        },
    )
    val on: Boolean get() = model.on
    /** Android will not show the notice: notifications were refused, or turned off while it is on. */
    val notificationsOff: Boolean get() = model.notificationsOff
    val supported: Boolean get() = OpenWifiNotice.supported

    fun toggle(want: Boolean) {
        if (!want) return apply(false)
        val needsAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        if (needsAsk) askNotifications() else apply(true)
    }

    fun onNotificationAnswer(granted: Boolean) {
        if (granted) OpenWifiNotice.setOn(context, true)
        model = model.answered(granted, OpenWifiNotice.notificationsAllowed(context))
    }

    /** Reads Android's notification state again: the user may have changed it in Settings. */
    fun refresh() {
        model = model.resumed(OpenWifiNotice.notificationsAllowed(context))
    }

    fun openNotificationSettings() = openAppNotificationSettings(context)

    private fun apply(value: Boolean) {
        OpenWifiNotice.setOn(context, value)
        model = model.applied(value, OpenWifiNotice.notificationsAllowed(context))
    }
}

@Composable
fun rememberWifiNoticeState(): WifiNoticeState {
    val context = LocalContext.current
    val state = remember { WifiNoticeState(context.applicationContext) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { state.refresh() }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission(), state::onNotificationAnswer)
    state.askNotifications = {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }
    return state
}
