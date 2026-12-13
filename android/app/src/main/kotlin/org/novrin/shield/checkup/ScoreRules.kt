package org.novrin.shield.checkup

/**
 * Every weight and threshold of the check-up, in one place (same spirit as the desktop's
 * `novrin-shield-net score`, whose weights also add up to 100).
 *
 * Score = 100 minus the weights of the checks that need attention. A check Android hides (unknown)
 * keeps its points: an unknown never lowers the score, it is shown as unknown instead. When no check
 * can be read at all there is no score.
 *
 * Bands mirror the desktop's score colours: good from 80, fair from 50 to 79, needs attention below 50.
 */
object ScoreRules {
    val WEIGHTS: Map<CheckId, Int> = mapOf(
        CheckId.SCREEN_LOCK to 25,        // the lock is what keeps a lost phone's data out of reach
        CheckId.SECURITY_PATCH to 20,     // known holes stay open until the patch is installed
        CheckId.DEVELOPER_OPTIONS to 10,  // USB debugging lets a computer install and control apps
        CheckId.INSTALL_APPS to 10,       // apps that can install other apps, outside the store's checks
        CheckId.ACCESSIBILITY to 10,      // an accessibility service can read and tap the whole screen
        CheckId.RISKY_PERMISSIONS to 10,  // SMS (sign-in codes), call log, location in the background
        CheckId.PRIVATE_DNS to 10,        // lookups encrypted to a chosen provider (the desktop offers Quad9)
        CheckId.DEVICE_ADMIN to 5,        // a device admin can lock or wipe the phone and resist removal
    )

    /** A patch level up to this many days old is OK (Android ships monthly; many makers quarterly). */
    const val PATCH_MAX_AGE_DAYS: Long = 90

    /**
     * Holding one of these makes RISKY_PERMISSIONS need attention. Camera and microphone holders are
     * listed for review but alone keep it OK: most phones have several legitimate ones.
     */
    val ATTENTION_PERMISSIONS: Set<RiskyPermission> = setOf(
        RiskyPermission.READ_SMS, RiskyPermission.RECEIVE_SMS, RiskyPermission.SEND_SMS,
        RiskyPermission.READ_CALL_LOG, RiskyPermission.ACCESS_BACKGROUND_LOCATION,
    )

    const val GOOD_FROM = 80
    const val FAIR_FROM = 50

    fun band(score: Int): Band = when {
        score >= GOOD_FROM -> Band.GOOD
        score >= FAIR_FROM -> Band.FAIR
        else -> Band.NEEDS_ATTENTION
    }
}
