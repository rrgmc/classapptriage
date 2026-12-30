package com.rrgmc.classapptriage.ui.messages

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.rrgmc.classapptriage.R
import com.rrgmc.classapptriage.api.Poll
import com.rrgmc.classapptriage.api.PollOption

/** The message's polls, with the outcome of the last answer below them. */
@Composable
internal fun PollCards(
    state: PollsState,
    onVote: (pollId: Long, optionId: Long) -> Unit,
    onReload: () -> Unit,
) {
    if (state.polls.isEmpty()) return
    state.polls.forEach { poll -> PollCard(poll, enabled = state.canVote) { onVote(poll.id, it) } }
    if (state.voting || state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium) }
    if (state.unconfirmed) {
        TextButton(onClick = onReload, enabled = !state.loading) { Text(stringResource(R.string.poll_reload)) }
    }
}

/** A poll with its options as buttons. Choosing one asks for confirmation first, as an answer is final. */
@Composable
private fun PollCard(poll: Poll, enabled: Boolean, onVote: (optionId: Long) -> Unit) {
    var confirming by rememberSaveable(poll.id) { mutableStateOf<Long?>(null) }
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Outlined.BarChart,
                    contentDescription = stringResource(R.string.row_surveys),
                    tint = MaterialTheme.colorScheme.primary,
                )
                Spacer(Modifier.width(8.dp))
                Text(poll.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
            }
            if (poll.maxChoices > 1 && poll.remaining > 0) {
                Text(
                    pluralStringResource(R.plurals.poll_remaining, poll.remaining, poll.remaining),
                    style = MaterialTheme.typography.bodySmall,
                    color = muted,
                )
            }
            poll.options.forEach { option ->
                if (option.id in poll.chosen) {
                    ChosenOption(option)
                } else {
                    OutlinedButton(
                        onClick = { confirming = option.id },
                        enabled = enabled && poll.canChoose(option.id),
                        shape = RoundedCornerShape(8.dp),
                        // A closed poll is still there to be read: keep its options legible.
                        colors = ButtonDefaults.outlinedButtonColors(disabledContentColor = muted),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(option.value, Modifier.weight(1f))
                    }
                }
            }
            val deadline = formatDeadline(poll.deadline, LocalConfiguration.current.locales[0])
            val status = when {
                poll.deleted -> stringResource(R.string.poll_deleted)
                poll.expired && deadline != null -> stringResource(R.string.poll_expired_at, deadline)
                poll.expired -> stringResource(R.string.poll_expired)
                deadline != null -> stringResource(R.string.poll_deadline, deadline)
                else -> null
            }
            status?.let {
                Text(
                    it,
                    style = MaterialTheme.typography.bodySmall,
                    color = if (poll.deleted) MaterialTheme.colorScheme.error else muted,
                )
            }
        }
    }

    poll.options.find { it.id == confirming }?.let { option ->
        AlertDialog(
            onDismissRequest = { confirming = null },
            title = { Text(stringResource(R.string.poll_confirm_title)) },
            text = { Text(stringResource(R.string.poll_confirm_body, option.value)) },
            confirmButton = {
                TextButton(onClick = {
                    confirming = null
                    onVote(option.id)
                }) { Text(stringResource(R.string.poll_send)) }
            },
            dismissButton = { TextButton(onClick = { confirming = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ChosenOption(option: PollOption) {
    Surface(
        shape = RoundedCornerShape(8.dp),
        color = MaterialTheme.colorScheme.primaryContainer,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(Modifier.padding(horizontal = 24.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.poll_your_answer), style = MaterialTheme.typography.labelSmall)
                Text(option.value, style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.width(8.dp))
            Icon(Icons.Filled.Check, contentDescription = null)
        }
    }
}
