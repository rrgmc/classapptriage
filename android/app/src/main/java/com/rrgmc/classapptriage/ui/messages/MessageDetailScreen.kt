package com.rrgmc.classapptriage.ui.messages

import android.content.ActivityNotFoundException
import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.List
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.MarkEmailRead
import androidx.compose.material.icons.filled.MarkEmailUnread
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.outlined.AttachFile
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material.icons.outlined.Videocam
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import coil3.compose.AsyncImage
import com.rrgmc.classapptriage.AppContainer
import com.rrgmc.classapptriage.R
import com.rrgmc.classapptriage.api.ClassAppClient
import com.rrgmc.classapptriage.api.ClassAppException
import com.rrgmc.classapptriage.api.Media
import com.rrgmc.classapptriage.api.MessageDetail
import com.rrgmc.classapptriage.api.MessageStatus
import com.rrgmc.classapptriage.api.Report
import com.rrgmc.classapptriage.api.UnauthorizedException
import com.rrgmc.classapptriage.share.ShareFormat
import com.rrgmc.classapptriage.share.Shareable
import com.rrgmc.classapptriage.ui.appViewModel
import com.rrgmc.classapptriage.ui.formatElapsed
import com.rrgmc.classapptriage.ui.userMessage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.time.Instant

data class MessageDetailState(
    val loading: Boolean = true,
    val detail: MessageDetail? = null,
    val error: String? = null,
)

/** Progress of a share: [ready] or [error] is set once, until the screen has handled it. */
data class ShareState(val working: Boolean = false, val ready: Shareable? = null, val error: String? = null)

/** Loads the full message (MessageQuery) and its polls. Status changes go through the list view model. */
class MessageDetailViewModel(
    private val container: AppContainer,
    private val id: Long,
    private val entityId: Long,
) : ViewModel() {
    private val _state = MutableStateFlow(MessageDetailState())
    val state: StateFlow<MessageDetailState> = _state.asStateFlow()

    private val _polls = MutableStateFlow(PollsState())
    val polls: StateFlow<PollsState> = _polls.asStateFlow()

    private val _share = MutableStateFlow(ShareState())
    val share: StateFlow<ShareState> = _share.asStateFlow()

    init {
        load()
        loadPolls()
    }

    /** Prepares the message in [format]; the result arrives in [share]. */
    fun share(format: ShareFormat, unsupported: List<UnsupportedContent>) {
        val detail = _state.value.detail ?: return
        if (_share.value.working) return
        _share.value = ShareState(working = true)
        viewModelScope.launch {
            _share.value = try {
                ShareState(ready = container.sharer.prepare(detail, unsupported, format))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                ShareState(error = e.userMessage(container.res))
            }
        }
    }

    fun shareHandled() {
        _share.value = ShareState()
    }

    fun load() {
        val client = container.client() ?: return
        _state.value = _state.value.copy(loading = true, error = null)
        viewModelScope.launch {
            _state.value = try {
                MessageDetailState(loading = false, detail = client.message(id, entityId))
            } catch (e: UnauthorizedException) {
                container.sessionExpired()
                return@launch
            } catch (e: Exception) {
                MessageDetailState(loading = false, error = e.userMessage(container.res))
            }
        }
    }

    /** Loads the polls. On failure the ones already shown are kept, still blocked if a vote is unconfirmed. */
    fun loadPolls() {
        val client = container.client()
        if (client == null || entityId == 0L) {
            _polls.value = PollsState(loading = false)
            return
        }
        _polls.value = _polls.value.copy(loading = true)
        viewModelScope.launch {
            _polls.value = try {
                PollsState(loading = false, polls = client.polls(id, entityId))
            } catch (e: UnauthorizedException) {
                container.sessionExpired()
                return@launch
            } catch (e: ClassAppException) {
                _polls.value.copy(loading = false)
            }
        }
    }

    /** Sends an answer, which can't be undone: the caller has confirmed it with the user. */
    fun vote(pollId: Long, optionId: Long) {
        val client = container.client() ?: return
        val before = _polls.value
        if (!before.canVote || before.polls.none { it.id == pollId && it.canChoose(optionId) }) return
        _polls.value = before.copy(voting = true, error = null)
        viewModelScope.launch {
            val result = try {
                client.voteAndReload(before.polls, id, entityId, pollId, optionId)
            } catch (e: UnauthorizedException) {
                container.sessionExpired()
                return@launch
            }
            _polls.value = PollsState(
                loading = false,
                polls = result.polls,
                unconfirmed = result.unconfirmed,
                error = when {
                    result.unconfirmed -> container.res.getString(R.string.poll_vote_unconfirmed)
                    else -> result.error?.let { container.res.getString(R.string.poll_vote_failed, it.userMessage(container.res)) }
                },
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MessageDetailScreen(id: Long, listVm: MessagesViewModel, onBack: () -> Unit) {
    val vm = appViewModel(key = "message-$id") { MessageDetailViewModel(it, id, listVm.state.value.entityId) }
    val state by vm.state.collectAsState()
    val polls by vm.polls.collectAsState()
    val list by listVm.state.collectAsState()
    val listed = remember(list) { listVm.find(id) }
    val detail = state.detail
    var confirmDelete by remember { mutableStateOf(false) }

    // In-app changes win over the server's unread folder (see MessagesState.isRead).
    val readState = listed?.message?.let { list.isRead(it) }
    val read = readState ?: true

    // Opening a message marks it read, once per opening: after "Mark unread"
    // it stays unread while this screen is shown (also across rotation).
    var autoMarked by rememberSaveable(id) { mutableStateOf(false) }
    LaunchedEffect(id, readState, list.working) {
        if (!autoMarked && listed != null && readState != true && !list.working) {
            autoMarked = true
            listVm.apply(listOf(id), MessageStatus.READ, quiet = true)
        }
    }
    val sender = detail?.entity ?: listed?.message?.entity
    // For sharing: a shared copy doesn't carry the polls, so it names them as missing.
    val unsupported = unsupportedContent(listed?.message)

    val share by vm.share.collectAsState()
    val context = LocalContext.current
    LaunchedEffect(share) {
        share.ready?.let { context.startActivity(it.chooser(context)) }
        share.error?.let { Toast.makeText(context, it, Toast.LENGTH_LONG).show() }
        if (share.ready != null || share.error != null) vm.shareHandled()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(sender?.fullname.orEmpty(), maxLines = 1, overflow = TextOverflow.Ellipsis)
                },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back)) }
                },
                actions = {
                    ShareMenu(
                        enabled = detail != null && !share.working,
                        attachments = detail?.medias?.count { !it.uri.isNullOrBlank() } ?: 0,
                        onShare = { vm.share(it, unsupported) },
                    )
                    if (read) {
                        IconButton(onClick = { listVm.apply(listOf(id), MessageStatus.UNREAD) }, enabled = !list.working) {
                            Icon(Icons.Filled.MarkEmailUnread, stringResource(R.string.action_mark_unread))
                        }
                    } else {
                        IconButton(onClick = { listVm.apply(listOf(id), MessageStatus.READ) }, enabled = !list.working) {
                            Icon(Icons.Filled.MarkEmailRead, stringResource(R.string.action_mark_read))
                        }
                    }
                    IconButton(onClick = { confirmDelete = true }, enabled = !list.working) {
                        Icon(Icons.Filled.Delete, stringResource(R.string.delete))
                    }
                },
            )
        },
    ) { padding ->
        Column(Modifier.fillMaxSize().padding(padding)) {
            if (list.working || share.working) LinearProgressIndicator(Modifier.fillMaxWidth())
            when {
                detail == null && state.loading -> Box(Modifier.fillMaxSize()) {
                    CircularProgressIndicator(Modifier.align(Alignment.Center))
                }
                detail == null -> Column(
                    Modifier.fillMaxSize().padding(24.dp),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(state.error.orEmpty(), color = MaterialTheme.colorScheme.error)
                    Spacer(Modifier.size(12.dp))
                    Button(onClick = vm::load) { Text(stringResource(R.string.retry)) }
                }
                else -> MessageBody(
                    detail,
                    read,
                    inboxId = list.entityId,
                    inboxName = list.entityName,
                    unsupported = unsupportedContent(listed?.message, pollsShown = polls.loading || polls.polls.isNotEmpty()),
                    polls = polls,
                    onVote = vm::vote,
                    onReloadPolls = vm::loadPolls,
                )
            }
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.dialog_delete_title)) },
            text = { Text(pluralStringResource(R.plurals.confirm_delete_selected, 1, 1)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    listVm.apply(listOf(id), MessageStatus.DELETED, onSuccess = onBack)
                }) { Text(stringResource(R.string.delete)) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

/** The share button, with a menu of formats. */
@Composable
private fun ShareMenu(enabled: Boolean, attachments: Int, onShare: (ShareFormat) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { open = true }, enabled = enabled) {
            Icon(Icons.Filled.Share, stringResource(R.string.share))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            ShareFormat.entries.forEach { format ->
                val label = when (format) {
                    ShareFormat.TEXT -> stringResource(R.string.share_text)
                    ShareFormat.IMAGE -> stringResource(R.string.share_image)
                    ShareFormat.PDF -> stringResource(R.string.share_pdf)
                    ShareFormat.ATTACHMENTS ->
                        if (attachments > 0) stringResource(R.string.share_attachments, attachments) else return@forEach
                }
                DropdownMenuItem(text = { Text(label) }, onClick = {
                    open = false
                    onShare(format)
                })
            }
        }
    }
}

@Composable
private fun MessageBody(
    m: MessageDetail,
    read: Boolean,
    inboxId: Long,
    inboxName: String,
    unsupported: List<UnsupportedContent>,
    polls: PollsState,
    onVote: (pollId: Long, optionId: Long) -> Unit,
    onReloadPolls: () -> Unit,
) {
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Avatar(
                name = m.entity?.fullname.orEmpty(),
                pictureUri = m.entity?.picture?.uri,
                unread = !read,
                background = MaterialTheme.colorScheme.surface,
            )
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(m.entity?.fullname.orEmpty(), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                recipientsText(m, inboxId, inboxName)?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall, color = muted)
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(formatElapsed(m.sentAt ?: m.created, Instant.now()), style = MaterialTheme.typography.labelMedium, color = muted)
                m.label?.takeIf { it.title.isNotEmpty() }?.let {
                    Spacer(Modifier.size(4.dp))
                    LabelChip(it.title, it.color)
                }
            }
        }
        val title = m.subject?.takeIf { it.isNotBlank() } ?: m.summary
        Text(title, style = MaterialTheme.typography.headlineSmall)
        HorizontalDivider()
        // `rendered` is what the official app shows; `content` can be empty
        // (e.g. when the message is only a report).
        val raw = m.rendered?.takeIf { it.isNotBlank() } ?: m.content.orEmpty()
        // Unknown embedded objects can't be drawn and would show as an "OBJ" box:
        // they are dropped, and explained below.
        val body = remember(raw) { parseBody(raw) }
        val reports = m.reports.filter { it.results.isNotEmpty() }
        val hasPolls = polls.loading || polls.polls.isNotEmpty()
        val notices = unsupported.ifEmpty { if (body.hasUnknownObjects && !hasPolls) listOf(null) else emptyList() }
        body.blocks.forEach { block ->
            when (block) {
                is BodyBlock.Text -> SelectionContainer { Text(block.text, style = MaterialTheme.typography.bodyLarge) }
                is BodyBlock.Image -> BodyImage(block.image)
            }
        }
        if (body.blocks.isEmpty() && reports.isEmpty() && m.medias.isEmpty() && notices.isEmpty() && !hasPolls) {
            Text(stringResource(R.string.detail_empty), color = muted)
        }
        reports.forEach { ReportCard(it) }
        PollCards(polls, onVote, onReloadPolls)
        notices.forEach { UnsupportedCard(it) }
        if (m.medias.isNotEmpty()) {
            HorizontalDivider()
            Text(stringResource(R.string.detail_attachments), style = MaterialTheme.typography.titleSmall)
            m.medias.forEach { MediaItem(it) }
        }
        if (inboxId != 0L) {
            HorizontalDivider()
            OpenOnWeb(ClassAppClient.messageWebUrl(inboxId, m.id))
        }
    }
}

/** Opens the message in the ClassApp web app (or the official app, if it handles the link). */
@Composable
private fun OpenOnWeb(url: String) {
    val open = rememberOpener()
    TextButton(onClick = { open(url) }) {
        Icon(Icons.AutoMirrored.Outlined.OpenInNew, contentDescription = null, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(8.dp))
        Text(stringResource(R.string.detail_open_web))
    }
}

/** A report as a card of field/value rows, like the official app. */
@Composable
private fun ReportCard(report: Report) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        modifier = Modifier.fillMaxWidth(),
    ) {
        SelectionContainer {
            Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.AutoMirrored.Outlined.List, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.width(8.dp))
                    Text(report.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                }
                report.results.forEachIndexed { i, r ->
                    if (i > 0) HorizontalDivider()
                    Row(Modifier.fillMaxWidth()) {
                        Text(r.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.width(12.dp))
                        Text(r.displayValue, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }
}

/** An item this app can't show ([kind] null when unknown), pointing to the official app. */
@Composable
private fun UnsupportedCard(kind: UnsupportedContent?) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(kind?.icon ?: Icons.Outlined.Info, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    stringResource(kind?.label ?: R.string.detail_unsupported_title),
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                )
                Text(
                    stringResource(kind?.body ?: R.string.detail_unsupported_body),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

/** Returns a function that opens an address in another app, or says that it can't. */
@Composable
private fun rememberOpener(): (String?) -> Unit {
    val context = LocalContext.current
    val failed = stringResource(R.string.detail_open_failed)
    return { uri ->
        try {
            if (uri.isNullOrBlank()) throw ActivityNotFoundException()
            context.startActivity(Intent(Intent.ACTION_VIEW, uri.toUri()))
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(context, failed, Toast.LENGTH_SHORT).show()
        }
    }
}

/**
 * A picture of the body, as wide as the screen allows but, as on the web, not
 * enlarged beyond one dp per pixel. Tapping opens its link, or the picture.
 */
@Composable
private fun BodyImage(image: InlineImage) {
    val open = rememberOpener()
    var pixels by remember(image) { mutableStateOf<Int?>(null) }
    var failed by remember(image) { mutableStateOf(false) }
    if (failed) {
        TextButton(onClick = { failed = false }) {
            Icon(Icons.Outlined.Image, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.detail_image_failed))
        }
        return
    }
    val target = image.link ?: image.uri.takeIf(::isWebUri)
    AsyncImage(
        model = image.uri,
        contentDescription = stringResource(R.string.detail_image),
        contentScale = ContentScale.FillWidth,
        onSuccess = { pixels = it.result.image.width },
        onError = { failed = true },
        modifier = Modifier
            .then(pixels?.let { Modifier.widthIn(max = it.dp) } ?: Modifier.heightIn(min = 80.dp))
            .fillMaxWidth()
            .then(if (target != null) Modifier.clickable { open(target) } else Modifier),
    )
}

/** Images are shown inline; every attachment opens in an external app on tap. */
@Composable
private fun MediaItem(media: Media) {
    val opener = rememberOpener()
    // Plain `uri` of an image is a low-res rendition; show and open the one the web app uses.
    val imageUri = media.original?.takeIf { it.isNotBlank() } ?: media.uri
    val open = { opener(if (media.type == "IMAGE") imageUri else media.uri) }
    if (media.type == "IMAGE" && !media.uri.isNullOrBlank()) {
        AsyncImage(
            model = imageUri,
            contentDescription = media.filename,
            contentScale = ContentScale.FillWidth,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 80.dp)
                .clip(RoundedCornerShape(8.dp))
                .clickable(onClick = open),
        )
        return
    }
    val icon = when (media.type) {
        "IMAGE" -> Icons.Outlined.Image
        "VIDEO" -> Icons.Outlined.Videocam
        "AUDIO" -> Icons.Outlined.Mic
        else -> Icons.Outlined.AttachFile
    }
    Surface(
        shape = RoundedCornerShape(8.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        modifier = Modifier.fillMaxWidth().clickable(onClick = open),
    ) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, contentDescription = null)
            Spacer(Modifier.width(12.dp))
            Text(
                media.filename ?: media.uri.orEmpty(),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            if (media.size > 0) {
                Spacer(Modifier.width(8.dp))
                Text(formatSize(media.size), style = MaterialTheme.typography.labelSmall)
            }
        }
    }
}

private fun formatSize(bytes: Long): String = when {
    bytes >= 1_000_000 -> "%.1f MB".format(bytes / 1_000_000.0)
    bytes >= 1_000 -> "%.0f KB".format(bytes / 1_000.0)
    else -> "$bytes B"
}

/**
 * "To:" line. `toEntity` is only one recipient, so for received messages show
 * the recipient groups (tags) or this inbox, plus how many others got it.
 */
@Composable
private fun recipientsText(m: MessageDetail, inboxId: Long, inboxName: String): String? {
    val sent = inboxId != 0L && m.entity?.id == inboxId
    if (sent || inboxName.isEmpty()) {
        val to = m.toEntity?.fullname?.takeIf { it.isNotEmpty() } ?: return null
        val others = m.recipientsCount - 1
        return if (others > 0) pluralStringResource(R.plurals.detail_to_more, others, to, others)
        else stringResource(R.string.detail_to, to)
    }
    if (m.tags.isNotEmpty()) return stringResource(R.string.detail_to, m.tags.joinToString(", ") { it.name })
    val others = m.recipientsCount - 1
    return if (others > 0) pluralStringResource(R.plurals.detail_to_more, others, inboxName, others)
    else stringResource(R.string.detail_to, inboxName)
}
