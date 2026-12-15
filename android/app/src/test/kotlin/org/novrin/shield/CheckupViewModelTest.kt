package org.novrin.shield

import android.os.Looper
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.checkup.allOk
import org.novrin.shield.ui.RunState
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** The timed run: Stop ends it and keeps the report from before. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class CheckupViewModelTest {
    /** The first read finds every check OK; every later read finds Developer options on. */
    private val firstFacts = allOk()
    private val laterFacts = allOk().copy(developerOptions = true)
    private var reads = 0
    private val read = { if (reads++ == 0) firstFacts else laterFacts }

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
    fun `Stop ends a run and keeps the previous report, and the stopped run's report never appears`() {
        val first = Checkup.run(firstFacts)
        val later = Checkup.run(laterFacts)
        assertNotEquals("the two reads must differ for this test to mean anything", first, later)

        val vm = CheckupViewModel()
        vm.run(read, motion = false)
        settle(vm) { !vm.state.running }
        assertEquals(first, vm.state.report)

        vm.run(read, motion = true)
        settle(vm) { vm.state.active >= 0 }
        assertTrue(vm.state.running)
        assertEquals(2, reads)
        vm.stop()
        assertEquals(RunState(report = first), vm.state)

        // The stopped run never comes back: not its steps, not its report.
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(30))
        assertEquals(RunState(report = first), vm.state)
        assertNotEquals(later, vm.state.report)
    }
}
