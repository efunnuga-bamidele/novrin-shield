package org.novrin.shield.facts

import java.time.LocalDate
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.novrin.shield.checkup.PrivateDns
import org.novrin.shield.checkup.PrivateDnsMode

class FactParsingTest {
    @Test
    fun `a security patch level parses as a date`() {
        assertEquals(LocalDate.of(2026, 11, 5), parsePatchDate("2026-11-05"))
    }

    @Test
    fun `a missing or odd security patch level is unknown`() {
        assertNull(parsePatchDate(null))
        assertNull(parsePatchDate(""))
        assertNull(parsePatchDate("November 2026"))
    }

    @Test
    fun `enabled accessibility services give their packages once each`() {
        assertEquals(
            listOf("com.example.a", "com.example.b"),
            parseAccessibilityPackages("com.example.a/.Service:com.example.b/com.example.b.Reader:com.example.a/.Other"),
        )
    }

    @Test
    fun `no enabled accessibility services is an empty list`() {
        assertEquals(emptyList<String>(), parseAccessibilityPackages(null))
        assertEquals(emptyList<String>(), parseAccessibilityPackages(""))
    }

    @Test
    fun `private DNS modes map to Settings' choices`() {
        assertEquals(PrivateDns(PrivateDnsMode.OFF, null), parsePrivateDns("off", "dns.quad9.net"))
        assertEquals(PrivateDns(PrivateDnsMode.AUTOMATIC, null), parsePrivateDns("opportunistic", null))
        assertEquals(PrivateDns(PrivateDnsMode.HOSTNAME, "dns.quad9.net"), parsePrivateDns("hostname", "dns.quad9.net"))
    }

    @Test
    fun `an unset or unrecognised private DNS mode is unknown`() {
        assertNull(parsePrivateDns(null, null))
        assertNull(parsePrivateDns("something-new", null))
    }
}
