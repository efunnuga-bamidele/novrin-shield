package org.novrin.shield.facts

import java.time.LocalDate
import java.time.format.DateTimeParseException
import org.novrin.shield.checkup.PrivateDns
import org.novrin.shield.checkup.PrivateDnsMode

// Plain-Kotlin parsing of the strings Android hands back, kept apart from the readers so it is unit-tested.

/** Build.VERSION.SECURITY_PATCH, "YYYY-MM-DD"; anything else is unknown. */
internal fun parsePatchDate(value: String?): LocalDate? = try {
    value?.takeIf { it.isNotBlank() }?.let { LocalDate.parse(it.trim()) }
} catch (e: DateTimeParseException) {
    null
}

/** Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, "pkg/cls:pkg/cls"; the packages, once each. */
internal fun parseAccessibilityPackages(value: String?): List<String> =
    value.orEmpty().split(':').map { it.substringBefore('/').trim() }.filter { it.isNotEmpty() }.distinct()

/** Settings.Global private_dns_mode ("off", "opportunistic", "hostname") and private_dns_specifier. */
internal fun parsePrivateDns(mode: String?, specifier: String?): PrivateDns? = when (mode?.trim()) {
    "off" -> PrivateDns(PrivateDnsMode.OFF, null)
    "opportunistic" -> PrivateDns(PrivateDnsMode.AUTOMATIC, null)
    "hostname" -> PrivateDns(PrivateDnsMode.HOSTNAME, specifier?.trim())
    else -> null
}
