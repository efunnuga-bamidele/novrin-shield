package org.novrin.shield

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.checkup.Report
import org.novrin.shield.facts.DeviceFactsReader

/** Holds the last report across configuration changes (rotation, dark mode, window size). */
class CheckupViewModel : ViewModel() {
    var report by mutableStateOf<Report?>(null)
        private set
    var checking by mutableStateOf(false)
        private set

    fun run(reader: DeviceFactsReader) {
        if (checking) return
        checking = true
        viewModelScope.launch {
            try {
                report = withContext(Dispatchers.Default) { Checkup.run(reader.read()) }
            } finally {
                checking = false
            }
        }
    }
}
