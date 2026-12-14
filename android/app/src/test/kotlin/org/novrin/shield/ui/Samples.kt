package org.novrin.shield.ui

import org.novrin.shield.checkup.AppRef
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.checkup.PrivateDns
import org.novrin.shield.checkup.PrivateDnsMode
import org.novrin.shield.checkup.Report
import org.novrin.shield.checkup.RiskyApp
import org.novrin.shield.checkup.RiskyPermission
import org.novrin.shield.checkup.TODAY
import org.novrin.shield.checkup.allOk

/** The screens' sample reports, as the mockup's done screen: OK, needing attention and unknown checks. */
object Samples {
    private val chrome = AppRef("com.android.chrome", "Chrome")
    private val files = AppRef("com.google.android.apps.nbu.files", "Files")
    private val maps = AppRef("com.google.android.apps.maps", "Maps")

    /** Screen lock OK, patch / developer options / installers / permissions need attention, Private DNS unknown. */
    val mixed: Report = Checkup.run(
        allOk().copy(
            patchDate = TODAY.minusDays(120),
            developerOptions = true,
            adbEnabled = false,
            installerApps = listOf(chrome, files),
            riskyPermissionApps = listOf(
                RiskyApp(maps, setOf(RiskyPermission.ACCESS_BACKGROUND_LOCATION)),
                RiskyApp(files, setOf(RiskyPermission.READ_SMS, RiskyPermission.CAMERA)),
            ),
            privateDns = null,
        ),
    )

    val allGood: Report = Checkup.run(allOk().copy(privateDns = PrivateDns(PrivateDnsMode.HOSTNAME, "dns.quad9.net")))

    /** The running state with check [index] (0-based) active, before or after its result is in. */
    fun running(report: Report, index: Int, resolved: Boolean): RunState =
        revealSteps(report, motion = false).first { (s, _) -> s.active == index && s.activeResolved == resolved }.first

    val wifi = WifiSetting(on = true, notificationsOff = false, supported = true, onToggle = {}, onOpenNotificationSettings = {})
}
