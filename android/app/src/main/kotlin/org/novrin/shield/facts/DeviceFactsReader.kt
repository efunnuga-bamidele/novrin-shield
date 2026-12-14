package org.novrin.shield.facts

import android.app.AppOpsManager
import android.app.KeyguardManager
import android.app.admin.DevicePolicyManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import android.provider.Settings
import java.time.LocalDate
import org.novrin.shield.checkup.AppRef
import org.novrin.shield.checkup.DeviceFacts
import org.novrin.shield.checkup.PrivateDns
import org.novrin.shield.checkup.PrivateDnsMode
import org.novrin.shield.checkup.RiskyApp
import org.novrin.shield.checkup.RiskyPermission

/**
 * Reads the check-up's facts from Android. Whatever Android refuses (an exception, a missing service)
 * becomes null, which the check engine shows as unknown.
 *
 * App lists cover apps that are not part of the system image (no ApplicationInfo.FLAG_SYSTEM). An
 * updated system app keeps FLAG_SYSTEM and is left out too: its update must carry the maker's own
 * signature, so it is still the phone's preinstalled app (the SMS app, Play services as device admin),
 * and listing it would flag every phone. Run off the main thread: it lists every installed package.
 */
class DeviceFactsReader(private val context: Context) {
    private val pm: PackageManager = context.packageManager

    fun read(today: LocalDate = LocalDate.now()): DeviceFacts {
        val apps = orNull { userPackages() }
        return DeviceFacts(
            screenLockSecure = orNull { context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure },
            patchDate = parsePatchDate(Build.VERSION.SECURITY_PATCH),
            today = today,
            developerOptions = globalFlag(Settings.Global.DEVELOPMENT_SETTINGS_ENABLED),
            adbEnabled = globalFlag(Settings.Global.ADB_ENABLED),
            installerApps = apps?.let { orNull { installers(it) } },
            accessibilityApps = apps?.let { orNull { accessibility(it) } },
            deviceAdminApps = apps?.let { orNull { deviceAdmins(it) } },
            riskyPermissionApps = apps?.let { riskyApps(it) },
            privateDns = orNull { privateDnsFromSettings() } ?: orNull { privateDnsFromNetwork() },
        )
    }

    private class UserApp(val ref: AppRef, val info: PackageInfo) {
        val uid: Int get() = info.applicationInfo!!.uid
        fun granted(permission: String): Boolean {
            val names = info.requestedPermissions ?: return false
            val flags = info.requestedPermissionsFlags ?: return false
            val i = names.indexOf(permission)
            return i >= 0 && flags[i] and PackageInfo.REQUESTED_PERMISSION_GRANTED != 0
        }
        fun requests(permission: String): Boolean = info.requestedPermissions?.contains(permission) == true
    }

    private fun userPackages(): Map<String, UserApp> {
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(PackageManager.GET_PERMISSIONS)
        }
        return packages
            .filter { p -> p.applicationInfo?.let { it.flags and ApplicationInfo.FLAG_SYSTEM == 0 } == true }
            .associate { p -> p.packageName to UserApp(AppRef(p.packageName, p.applicationInfo!!.loadLabel(pm).toString()), p) }
    }

    // "Install unknown apps": the REQUEST_INSTALL_PACKAGES app-op (no public constant for its name).
    // MODE_DEFAULT falls back to the permission's grant.
    private fun installers(apps: Map<String, UserApp>): List<AppRef> {
        val appOps = context.getSystemService(AppOpsManager::class.java) ?: error("no AppOpsManager")
        return apps.values.filter { it.requests(REQUEST_INSTALL_PACKAGES) }.filter { app ->
            when (appOps.unsafeCheckOpNoThrow(OP_REQUEST_INSTALL_PACKAGES, app.uid, app.ref.packageName)) {
                AppOpsManager.MODE_ALLOWED -> true
                AppOpsManager.MODE_DEFAULT -> app.granted(REQUEST_INSTALL_PACKAGES)
                else -> false
            }
        }.map { it.ref }
    }

    private fun accessibility(apps: Map<String, UserApp>): List<AppRef> =
        parseAccessibilityPackages(Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES))
            .mapNotNull { apps[it]?.ref }

    private fun deviceAdmins(apps: Map<String, UserApp>): List<AppRef> {
        val dpm = context.getSystemService(DevicePolicyManager::class.java) ?: error("no DevicePolicyManager")
        return dpm.activeAdmins.orEmpty().map { it.packageName }.distinct().mapNotNull { apps[it]?.ref }
    }

    private fun riskyApps(apps: Map<String, UserApp>): List<RiskyApp> = apps.values.mapNotNull { app ->
        val held = RISKY.filterValues { app.granted(it) }.keys
        if (held.isEmpty()) null else RiskyApp(app.ref, held)
    }

    private fun globalFlag(name: String): Boolean? = orNull { Settings.Global.getInt(context.contentResolver, name, 0) != 0 }

    // Settings' own keys (hidden, no public constant). Null when unset or unreadable; then the network is asked.
    private fun privateDnsFromSettings(): PrivateDns? {
        val resolver = context.contentResolver
        return parsePrivateDns(Settings.Global.getString(resolver, "private_dns_mode"), Settings.Global.getString(resolver, "private_dns_specifier"))
    }

    // The active network's LinkProperties: in use with a hostname, or in use automatically. Not in use
    // could be Off or Automatic on a network without encrypted DNS, so it stays unknown.
    private fun privateDnsFromNetwork(): PrivateDns? {
        val cm = context.getSystemService(ConnectivityManager::class.java) ?: return null
        val lp = cm.getLinkProperties(cm.activeNetwork ?: return null) ?: return null
        if (!lp.isPrivateDnsActive) return null
        val host = lp.privateDnsServerName
        return if (host.isNullOrBlank()) PrivateDns(PrivateDnsMode.AUTOMATIC, null) else PrivateDns(PrivateDnsMode.HOSTNAME, host)
    }

    private inline fun <T> orNull(read: () -> T?): T? = try {
        read()
    } catch (e: RuntimeException) {
        // SecurityException, IllegalArgumentException, IllegalStateException, and the system dying
        // under us (DeadSystemException, "Package manager has died"): only this fact is unknown.
        null
    }

    private companion object {
        const val REQUEST_INSTALL_PACKAGES = "android.permission.REQUEST_INSTALL_PACKAGES"
        const val OP_REQUEST_INSTALL_PACKAGES = "android:request_install_packages"
        val RISKY: Map<RiskyPermission, String> = mapOf(
            RiskyPermission.READ_SMS to "android.permission.READ_SMS",
            RiskyPermission.RECEIVE_SMS to "android.permission.RECEIVE_SMS",
            RiskyPermission.SEND_SMS to "android.permission.SEND_SMS",
            RiskyPermission.READ_CALL_LOG to "android.permission.READ_CALL_LOG",
            RiskyPermission.ACCESS_BACKGROUND_LOCATION to "android.permission.ACCESS_BACKGROUND_LOCATION",
            RiskyPermission.CAMERA to "android.permission.CAMERA",
            RiskyPermission.RECORD_AUDIO to "android.permission.RECORD_AUDIO",
        )
    }
}
