package org.novrin.shield.wifi

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Re-arms the open Wi-Fi notice after a reboot or an app update, which drop its registration. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            OpenWifiNotice.rearm(context)
        }
    }
}
