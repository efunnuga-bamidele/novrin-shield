package org.novrin.shield

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.facts.DeviceFactsReader
import org.novrin.shield.ui.RunState
import org.novrin.shield.ui.revealSteps

/**
 * Holds the check-up across configuration changes (rotation, dark mode, window size). A run reads
 * the facts once, then shows the checks one by one (tokens section 9); [stop] keeps the last report.
 */
class CheckupViewModel : ViewModel() {
    var state by mutableStateOf(RunState())
        private set
    private var job: Job? = null

    /** [motion] off skips the waits between steps; the order is kept. */
    fun run(reader: DeviceFactsReader, motion: Boolean) {
        if (state.running) return
        val previous = state.report
        state = RunState(report = previous, running = true)
        job = viewModelScope.launch {
            val report = withContext(Dispatchers.Default) { Checkup.run(reader.read()) }
            for ((step, waitMs) in revealSteps(report, motion)) {
                if (waitMs > 0) delay(waitMs)
                state = step.copy(report = previous)
            }
            state = RunState(report = report)
        }
    }

    fun stop() {
        job?.cancel()
        state = RunState(report = state.report)
    }
}
