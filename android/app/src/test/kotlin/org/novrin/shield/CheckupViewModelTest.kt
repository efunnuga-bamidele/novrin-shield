package org.novrin.shield

import android.os.Looper
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.novrin.shield.facts.DeviceFactsReader
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** The timed run: Stop ends it and keeps the report from before. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class CheckupViewModelTest {
    private val reader = DeviceFactsReader(RuntimeEnvironment.getApplication())

    /** Lets the facts read (on Dispatchers.Default) come back and the main looper run what is due. */
    private fun settle(vm: CheckupViewModel, until: () -> Boolean) {
        repeat(400) {
            if (until()) return
            Thread.sleep(5)
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(50))
        }
        error("timed out, state ${vm.state}")
    }

    @Test
    fun `Stop ends a run and keeps the previous report`() {
        val vm = CheckupViewModel()
        vm.run(reader, motion = false)
        settle(vm) { !vm.state.running }
        val first = vm.state.report
        assertNotNull(first)

        vm.run(reader, motion = true)
        settle(vm) { vm.state.active >= 0 }
        assertTrue(vm.state.running)
        vm.stop()
        assertFalse(vm.state.running)
        assertEquals(first, vm.state.report)

        // The stopped run never comes back.
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(30))
        assertFalse(vm.state.running)
        assertEquals(first, vm.state.report)
    }
}
