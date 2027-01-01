package com.rrgmc.classapptriage.share

import android.app.Application
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.text.SpannableStringBuilder
import android.text.style.BulletSpan
import android.text.style.ImageSpan
import android.text.style.URLSpan
import android.webkit.MimeTypeMap
import androidx.core.app.ShareCompat
import androidx.core.content.FileProvider
import androidx.core.text.HtmlCompat
import coil3.imageLoader
import coil3.request.ErrorResult
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.rrgmc.classapp.ClassAppClient
import com.rrgmc.classapp.ClassAppException
import com.rrgmc.classapp.Media
import com.rrgmc.classapp.MessageDetail
import com.rrgmc.classapp.Moment
import com.rrgmc.classapp.MomentMedia
import com.rrgmc.classapptriage.R
import com.rrgmc.classapptriage.ui.messages.InlineImage
import com.rrgmc.classapptriage.ui.messages.OBJECT_CHAR
import com.rrgmc.classapptriage.ui.messages.UnsupportedContent
import com.rrgmc.classapptriage.ui.messages.inlineImages
import com.rrgmc.classapptriage.ui.messages.looksLikeHtml
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.TimeUnit

/** How a message is shared. */
enum class ShareFormat { TEXT, IMAGE, PDF, ATTACHMENTS }

/** Something ready to hand to another app: a text, or files. */
class Shareable(private val subject: String, private val text: String? = null, private val files: List<File> = emptyList()) {
    /** The system share sheet for it. */
    fun chooser(context: Context): Intent {
        val builder = ShareCompat.IntentBuilder(context).setSubject(subject).setChooserTitle(R.string.share)
        if (text != null) return builder.setType("text/plain").setText(text).createChooserIntent()
        builder.setType(commonMimeType(files.map { mimeType(it.extension) ?: "application/octet-stream" }))
        files.forEach { builder.addStream(FileProvider.getUriForFile(context, "${context.packageName}.shared", it)) }
        return builder.createChooserIntent().addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}

/** Turns messages and moments into [Shareable]s. Files go to the cache, where the FileProvider serves them. */
class MessageSharer(private val app: Application, client: OkHttpClient = ClassAppClient.defaultHttpClient) {
    private val root = File(app.cacheDir, "shared")
    // A video can take longer than the time limit of an API call.
    private val http by lazy { client.newBuilder().callTimeout(0, TimeUnit.SECONDS).build() }

    suspend fun prepare(m: MessageDetail, unsupported: List<UnsupportedContent>, format: ShareFormat): Shareable =
        withContext(Dispatchers.IO) {
            deleteOld()
            val title = m.subject?.takeIf { it.isNotBlank() } ?: m.summary
            val baseName = titleFileName(title)
            val images = if (format == ShareFormat.TEXT) emptyList() else m.medias.filter { it.isShownImage }
            val body = body(m.rendered?.takeIf { it.isNotBlank() } ?: m.content.orEmpty())
            val content = content(m, title, body, unsupported, images, bodyImages = format != ShareFormat.TEXT)
            suspend fun pictures() = (body.images.map { it.uri } + images.map { it.displayUri }).map { bitmap(it) }
            when (format) {
                ShareFormat.TEXT -> Shareable(title, text = content.plainText())
                ShareFormat.ATTACHMENTS -> Shareable(title, files = download(m.medias.map { RemoteFile(it.displayUri, it.filename) }, newDir()))
                ShareFormat.PDF -> {
                    val pages = MessagePages(content, pictures(), PageSpec.PDF)
                    val file = File(newDir(), shareFileName(baseName, "ClassApp", "pdf", mutableSetOf()))
                    pages.writePdf(file)
                    Shareable(title, files = listOf(file))
                }
                ShareFormat.IMAGE -> {
                    val pages = MessagePages(content, pictures(), PageSpec.IMAGE)
                    val dir = newDir()
                    Shareable(title, files = pages.writeImages(PageSpec.IMAGE_SCALE) { i, count ->
                        val name = if (count > 1) "$baseName ${i + 1}" else baseName
                        File(dir, shareFileName(name, "ClassApp", "jpg", mutableSetOf()))
                    })
                }
            }
        }

    /** The photos and videos [medias] of moment [m], without its caption. */
    suspend fun prepare(m: Moment, medias: List<MomentMedia>): Shareable = withContext(Dispatchers.IO) {
        deleteOld()
        val files = medias.map { RemoteFile(it.displayUri, it.origName, it.mimetype) }
        Shareable(m.entity?.fullname.orEmpty(), files = download(files, newDir()))
    }

    /** Opens [bytes] in another app, as a file named [name]. */
    fun viewIntent(name: String, bytes: ByteArray, mimetype: String): Intent {
        val file = File(newDir(), name).apply { writeBytes(bytes) }
        return Intent(Intent.ACTION_VIEW)
            .setDataAndType(FileProvider.getUriForFile(app, "${app.packageName}.shared", file), mimetype)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    /** Deletes every shared file, on logout. */
    fun clear() {
        root.deleteRecursively()
    }

    /** The receiving app may still be reading recent files, so only older ones go. */
    private fun deleteOld() {
        val limit = System.currentTimeMillis() - TimeUnit.DAYS.toMillis(1)
        root.listFiles()?.filter { it.lastModified() < limit }?.forEach { it.deleteRecursively() }
    }

    private fun newDir() = File(root, UUID.randomUUID().toString()).apply { mkdirs() }

    /**
     * [drawn] are the attachments shown as pictures; the names of the others are
     * listed. Without [bodyImages], the pictures of the body are named as missing.
     */
    private fun content(
        m: MessageDetail,
        title: String,
        body: Body,
        unsupported: List<UnsupportedContent>,
        drawn: List<Media>,
        bodyImages: Boolean,
    ): SharedMessage {
        val res = app.resources
        val names = (m.medias - drawn.toSet()).mapNotNull { it.filename?.takeIf(String::isNotBlank) }
        val missing = buildList {
            if (!bodyImages && body.images.isNotEmpty()) add(res.getString(R.string.row_images))
            if (unsupported.isEmpty() && body.hasUnknownObjects) add(res.getString(R.string.detail_unsupported_title))
            unsupported.forEach { add(res.getString(it.label)) }
        }
        return SharedMessage(
            title = title,
            sender = m.entity?.fullname.orEmpty(),
            date = formatDateTime(m.sentAt ?: m.created, res.configuration.locales[0]),
            body = body.text,
            reports = m.reports.filter { it.results.isNotEmpty() },
            footer = buildList {
                if (names.isNotEmpty()) add(res.getString(R.string.share_attachment_names, names.joinToString(", ")))
                if (missing.isNotEmpty()) add(res.getString(R.string.share_not_included, missing.joinToString(", ")))
            },
        )
    }

    /** A message's text without its [images], and whether it embedded anything else. */
    private class Body(val text: CharSequence, val images: List<InlineImage> = emptyList(), val hasUnknownObjects: Boolean = false)

    /** The styled body with link addresses and list bullets written out. */
    private fun body(raw: String): Body {
        if (!looksLikeHtml(raw)) return Body(raw.trim())
        val s = SpannableStringBuilder(HtmlCompat.fromHtml(raw, HtmlCompat.FROM_HTML_MODE_COMPACT))
        val objects = s.inlineImages()
        for (span in s.getSpans(0, s.length, URLSpan::class.java)) {
            val end = s.getSpanEnd(span)
            linkAddress(s.substring(s.getSpanStart(span), end), span.url.orEmpty())?.let { s.insert(end, " ($it)") }
        }
        for (span in s.getSpans(0, s.length, BulletSpan::class.java)) {
            s.insert(s.getSpanStart(span), "• ")
            s.removeSpan(span)
        }
        s.getSpans(0, s.length, ImageSpan::class.java).forEach(s::removeSpan)
        for (i in s.indices.reversed()) {
            if (s[i] == OBJECT_CHAR) s.delete(i, i + 1)
        }
        return Body(s.trim(), objects.filterNotNull(), hasUnknownObjects = null in objects)
    }

    private suspend fun bitmap(uri: String?): Bitmap {
        val request = ImageRequest.Builder(app).data(uri).allowHardware(false).build()
        return when (val result = app.imageLoader.execute(request)) {
            is SuccessResult -> result.image.toBitmap()
            is ErrorResult -> throw ClassAppException(app.getString(R.string.share_failed), result.throwable)
        }
    }

    /** A file to download; [mimetype] is used when the response has no specific type. */
    private class RemoteFile(val uri: String?, val name: String?, val mimetype: String? = null)

    private suspend fun download(files: List<RemoteFile>, dir: File): List<File> {
        val taken = mutableSetOf<String>()
        return files.filter { !it.uri.isNullOrBlank() }.map { remote ->
            runInterruptible {
                try {
                    http.newCall(Request.Builder().url(remote.uri!!).build()).execute().use { response ->
                        if (!response.isSuccessful) throw ClassAppException(app.getString(R.string.share_failed))
                        val body = response.body ?: throw IOException("empty response")
                        val type = body.contentType()?.let { "${it.type}/${it.subtype}" }
                            ?.takeIf { it != "application/octet-stream" } ?: remote.mimetype
                        val extension = type?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
                        // The server resizes images, which can change their format but not their name.
                        val converted = type?.startsWith("image/") == true &&
                            mimeType(remote.name.orEmpty().substringAfterLast('.', "")) != type
                        val file = File(dir, shareFileName(remote.name, "ClassApp", extension, taken, converted))
                        file.outputStream().use { body.byteStream().copyTo(it) }
                        file
                    }
                } catch (e: IOException) {
                    throw ClassAppException("download failed: ${e.message}", e)
                }
            }
        }
    }
}

private fun mimeType(extension: String): String? =
    MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension.lowercase())

private val Media.isShownImage get() = type == "IMAGE" && !displayUri.isNullOrBlank()
