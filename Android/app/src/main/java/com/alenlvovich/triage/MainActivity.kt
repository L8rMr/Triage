package com.alenlvovich.triage

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MainActivity : ComponentActivity() {
    private lateinit var discovery: Discovery

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        discovery = Discovery(this)
        setContent { TriageTheme { ConnectScreen(discovery) } }
    }

    override fun onStart() { super.onStart(); discovery.start() }
    override fun onStop() { discovery.stop(); super.onStop() }
}

@Composable
fun ConnectScreen(discovery: Discovery) {
    val found by discovery.found.collectAsState()
    var picked by remember { mutableStateOf<Found?>(null) }
    var address by remember { mutableStateOf("") }
    Surface(color = Palette.bg, modifier = Modifier.fillMaxSize()) {
        Column(
            Modifier.fillMaxSize().systemBarsPadding().padding(horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(24.dp))
            Pulse(if (found.isEmpty()) 0f else 72f, Palette.phosphor, Modifier.fillMaxWidth().height(140.dp))
            Spacer(Modifier.height(16.dp))
            Text(
                if (found.isEmpty()) "Looking for a pulse" else "Your computers",
                fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Palette.text,
            )
            Spacer(Modifier.height(6.dp))
            Text(
                if (found.isEmpty()) "Open Triage on your Mac or PC and turn on Settings › iPhone. Same Wi-Fi to pair; after that it works from anywhere."
                else "Computers on this Wi-Fi running Triage.",
                color = Palette.secondary, textAlign = TextAlign.Center, fontSize = 15.sp,
            )
            Spacer(Modifier.height(20.dp))
            LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.weight(1f, fill = false)) {
                items(found, key = { it.name }) { c -> ComputerCard(c) { picked = c } }
            }
            if (found.isEmpty()) {
                Spacer(Modifier.height(8.dp))
                CircularProgressIndicator(color = Palette.phosphor, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
            }
            Spacer(Modifier.height(20.dp))
            OutlinedTextField(
                value = address, onValueChange = { address = it }, singleLine = true,
                label = { Text("Not listed? Type its address") },
                placeholder = { Text("192.168.1.20") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                modifier = Modifier.fillMaxWidth(),
            )
            Spacer(Modifier.weight(1f))
            Text("Triage for Android · ${BuildConfigInfo.version}", color = Palette.secondary.copy(alpha = 0.6f), fontSize = 12.sp)
            Spacer(Modifier.height(10.dp))
        }
    }
    picked?.let { c ->
        AlertDialog(
            onDismissRequest = { picked = null },
            confirmButton = { TextButton(onClick = { picked = null }) { Text("OK") } },
            title = { Text(c.name) },
            text = { Text("Found your ${c.kind} at ${c.host}:${c.port}. Pairing and the rest of the app arrive in the next build.") },
            containerColor = Palette.card,
        )
    }
}

@Composable
private fun ComputerCard(c: Found, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth()
            .background(Palette.card, RoundedCornerShape(16.dp))
            .border(1.dp, Palette.stroke, RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(44.dp).background(Palette.phosphor.copy(alpha = 0.12f), CircleShape), contentAlignment = Alignment.Center) {
            Icon(if (c.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, tint = Palette.phosphor)
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(c.name, color = Palette.text, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
            Text("${c.kind} · on this Wi-Fi", color = Palette.secondary, fontSize = 13.sp)
        }
        Icon(Icons.Filled.ChevronRight, null, tint = Palette.secondary)
    }
}
