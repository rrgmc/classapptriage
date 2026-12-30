package com.rrgmc.classapptriage.updates

import com.rangelreale.updatecheck.manifestUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.time.Duration

private const val MAX_BYTES = 1024L * 1024

/** Fetches the update.json of the latest release from GitHub. It sends only the app's name and version. */
class ManifestSource(
    private val version: String,
    private val url: String = manifestUrl("rrgmc", "classapptriage"),
    timeout: Duration = Duration.ofSeconds(15),
) {
    // Made at the first use, which is once a day.
    private val http by lazy {
        OkHttpClient.Builder()
            .callTimeout(timeout)
            // Never from https to http.
            .followSslRedirects(false)
            .build()
    }

    /** Throws an [IOException]. */
    suspend fun fetch(): String = withContext(Dispatchers.IO) {
        val request = Request.Builder().url(url).header("User-Agent", "classapptriage-android/$version").build()
        http.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw IOException("HTTP ${response.code}")
            val source = response.body?.source() ?: throw IOException("no body")
            if (source.request(MAX_BYTES + 1)) throw IOException("larger than $MAX_BYTES bytes")
            source.readUtf8()
        }
    }
}
