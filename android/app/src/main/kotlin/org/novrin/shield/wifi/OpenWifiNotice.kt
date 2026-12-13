package org.novrin.shield.wifi

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiInfo
import android.os.Build
import androidx.core.content.edit
import androidx.core.net.toUri
import org.novrin.shield.MainActivity
import org.novrin.shield.R

/**
 * The open Wi-Fi notice. When on, Android sends [OpenWifiReceiver] a broadcast each time a Wi-Fi
 * network becomes available, even with the app closed (registerNetworkCallback with a PendingIntent).
 * The registration does not survive a reboot, an app update or a force stop, so [BootReceiver] and
 * the app's start re-register it.
 *
 * The security type comes from WifiInfo.getCurrentSecurityType() (API 31+) via the network's
 * capabilities. The app never asks for location: where Android withholds the type without it, the
 * result is unknown and no notice is shown (OpenWifi).
 */
object OpenWifiNotice {
    const val VPN_PACKAGE = "org.novrin.vpn"
    const val STORE_PACKAGE = "org.novrin.store"
    /** The Novrin Store's app page: its manifest registers novrin://app/<catalog id>. */
    const val STORE_VPN_PAGE = "novrin://app/novrin-vpn"

    private const val PREFS = "novrin_shield"
    private const val KEY_ON = "open_wifi_notice"
    private const val KEY_LAST_NETWORK = "open_wifi_last_network"
    private const val CHANNEL = "open_wifi"
    private const val NOTIFICATION_ID = 1

    /** The Android versions where the notice can work at all. */
    val supported: Boolean get() = Build.VERSION.SDK_INT >= OpenWifi.FIRST_SDK

    fun isOn(context: Context): Boolean = prefs(context).getBoolean(KEY_ON, false)

    fun setOn(context: Context, on: Boolean) {
        prefs(context).edit { putBoolean(KEY_ON, on) }
        if (on) {
            createChannel(context)
            register(context)
        } else {
            connectivity(context).unregisterNetworkCallback(callbackIntent(context))
        }
    }

    /** Re-arms the registration if the notice is on (after a reboot, an update, or at app start). */
    fun rearm(context: Context) {
        if (isOn(context) && supported) register(context)
    }

    fun notificationsAllowed(context: Context): Boolean =
        context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    fun onWifiAvailable(context: Context, network: Network) {
        val caps = connectivity(context).getNetworkCapabilities(network) ?: return
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) (caps.transportInfo as? WifiInfo)?.currentSecurityType else null
        if (OpenWifi.openness(Build.VERSION.SDK_INT, type) != WifiOpenness.OPEN) return
        // Android may announce the same connection more than once; one notice per connection.
        val handle = network.networkHandle
        val prefs = prefs(context)
        if (prefs.getLong(KEY_LAST_NETWORK, 0L) == handle) return
        prefs.edit { putLong(KEY_LAST_NETWORK, handle) }
        if (notificationsAllowed(context)) notify(context)
    }

    // Re-registering with an equal PendingIntent replaces the earlier registration.
    private fun register(context: Context) {
        val request = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build()
        connectivity(context).registerNetworkCallback(request, callbackIntent(context))
    }

    // Mutable: Android fills in the network (ConnectivityManager.EXTRA_NETWORK). Explicit, so only
    // this app's receiver gets it.
    private fun callbackIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, OpenWifiReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
    )

    private fun createChannel(context: Context) {
        val channel = NotificationChannel(CHANNEL, context.getString(R.string.wifi_channel_name), NotificationManager.IMPORTANCE_DEFAULT)
        channel.description = context.getString(R.string.wifi_channel_description)
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    private fun notify(context: Context) {
        createChannel(context)
        val (tap, tapText) = tapTarget(context)
        val text = context.getString(R.string.wifi_notification_text, context.getString(tapText))
        val notification = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(context.getColor(R.color.novrin_accent))
            .setContentTitle(context.getString(R.string.wifi_notification_title))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(PendingIntent.getActivity(context, 0, tap, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification)
    }

    /** Novrin VPN if installed; else its Novrin Store page if the Store is installed; else this notice's explanation. */
    private fun tapTarget(context: Context): Pair<Intent, Int> {
        val pm = context.packageManager
        pm.getLaunchIntentForPackage(VPN_PACKAGE)?.let { return it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) to R.string.wifi_tap_vpn }
        val store = Intent(Intent.ACTION_VIEW, STORE_VPN_PAGE.toUri()).setPackage(STORE_PACKAGE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (store.resolveActivity(pm) != null) return store to R.string.wifi_tap_store
        val explain = Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_SHOW, MainActivity.SHOW_WIFI_NOTICE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        return explain to R.string.wifi_tap_explain
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun connectivity(context: Context) = context.getSystemService(ConnectivityManager::class.java)
}
