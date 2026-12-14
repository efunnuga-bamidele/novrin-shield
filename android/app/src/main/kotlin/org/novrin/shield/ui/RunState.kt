package org.novrin.shield.ui

import org.novrin.shield.checkup.CheckResult
import org.novrin.shield.checkup.Report

/**
 * What the screen shows: idle (no report, not running), running (check [active] in progress, the
 * [finished] ones before it, [activeResolved] once its result is in), or done ([report]).
 */
data class RunState(
    val report: Report? = null,
    val running: Boolean = false,
    val active: Int = -1,
    val activeResult: CheckResult? = null,
    val activeResolved: Boolean = false,
    val finished: List<CheckResult> = emptyList(),
)

/**
 * The scan sequence (tokens section 9) as states and the wait before each: 500 ms, then per check
 * active, 700 ms (280 ms + one 420 ms resolve), resolved, 560 ms hold. Without motion every wait is 0.
 */
fun revealSteps(report: Report, motion: Boolean): List<Pair<RunState, Long>> {
    fun w(ms: Long) = if (motion) ms else 0L
    val steps = mutableListOf<Pair<RunState, Long>>()
    report.results.forEachIndexed { i, r ->
        val before = report.results.take(i)
        val active = RunState(running = true, active = i, activeResult = r, finished = before)
        steps += active to w(if (i == 0) 500 else 560)
        steps += active.copy(activeResolved = true) to w(700)
    }
    return steps
}
