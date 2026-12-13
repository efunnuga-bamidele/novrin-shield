package org.novrin.shield

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.novrin.shield.checkup.Checkup
import org.novrin.shield.checkup.Report
import org.novrin.shield.facts.DeviceFactsReader

// Placeholder: the check-up's results as plain text. The real UI comes with the Compose screens.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val reader = DeviceFactsReader(applicationContext)
        setContent {
            MaterialTheme {
                Surface(Modifier.fillMaxSize()) {
                    var report by remember { mutableStateOf<Report?>(null) }
                    LaunchedEffect(Unit) { report = withContext(Dispatchers.Default) { Checkup.run(reader.read()) } }
                    report?.let { ReportText(it) }
                }
            }
        }
    }
}

@Composable
private fun ReportText(report: Report) {
    val lines = listOf("Score: ${report.score.value ?: "-"} (${report.score.band ?: "-"})") +
        report.results.map { r -> "${r.id}: ${r.status}" + r.apps.joinToString { it.app.label }.let { if (it.isEmpty()) "" else " ($it)" } }
    LazyColumn(Modifier.padding(16.dp)) {
        items(lines) { Text(it, style = MaterialTheme.typography.bodyLarge) }
    }
}
