package com.rrgmc.classapptriage.ui.updates

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Update
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.core.net.toUri
import com.rangelreale.updatecheck.Update
import com.rrgmc.classapptriage.R
import com.rrgmc.classapptriage.updates.Updates
import com.rrgmc.classapptriage.updates.plainNotes

/** Tells about a newer version, once for each version. */
@Composable
fun UpdateDialog(updates: Updates) {
    val state by updates.state.collectAsState()
    val update = state.announced ?: return
    val context = LocalContext.current
    val notes = remember(update.notes) { plainNotes(update.notes) }
    AlertDialog(
        onDismissRequest = updates::dismiss,
        // The notice comes by itself, so a tap meant for the screen below must not close it.
        properties = DialogProperties(dismissOnClickOutside = false),
        title = { Text(stringResource(R.string.update_title, update.version)) },
        text = {
            Column(
                Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(stringResource(R.string.update_current, updates.currentVersion))
                if (notes.isNotEmpty()) Text(notes)
            }
        },
        confirmButton = {
            TextButton(onClick = { download(context, updates, update) }) { Text(stringResource(R.string.update_download)) }
        },
        dismissButton = { TextButton(onClick = updates::dismiss) { Text(stringResource(R.string.update_later)) } },
    )
}

/** The setting, and the newest version that is known, for the menu of the messages. */
@Composable
fun UpdateMenuItems(updates: Updates, onClose: () -> Unit) {
    if (!updates.canCheck) return
    val state by updates.state.collectAsState()
    val context = LocalContext.current
    DropdownMenuItem(
        text = { Text(stringResource(R.string.action_check_updates)) },
        leadingIcon = { Icon(Icons.Filled.Update, null) },
        trailingIcon = { Checkbox(checked = state.enabled, onCheckedChange = null) },
        onClick = { onClose(); updates.setEnabled(!state.enabled) },
    )
    state.newest?.let { update ->
        DropdownMenuItem(
            text = { Text(stringResource(R.string.action_download_update, update.version)) },
            leadingIcon = { Icon(Icons.Filled.Download, null) },
            onClick = { onClose(); download(context, updates, update) },
        )
    }
}

/** Opens the APK of the version in the browser, or its release page when it has none. */
private fun download(context: Context, updates: Updates, update: Update) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, update.downloadUrl.toUri()))
        updates.dismiss()
    } catch (_: ActivityNotFoundException) {
        Toast.makeText(context, R.string.update_open_failed, Toast.LENGTH_SHORT).show()
    }
}
