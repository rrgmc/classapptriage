package com.rrgmc.classapptriage.ui.about

import android.content.Context
import com.rrgmc.classapptriage.R

/** A library in the app, and the text of its license. */
data class LibraryLicense(val name: String, val text: String)

/**
 * The licenses of the libraries in the app. The oss-licenses Gradle plugin collects them for every release build, so
 * the list follows the dependencies. A debug build only has a placeholder.
 */
fun loadLicenses(context: Context): List<LibraryLicense> {
    fun raw(id: Int) = context.resources.openRawResource(id).use { it.readBytes() }
    return parseLicenses(
        metadata = raw(R.raw.third_party_license_metadata).decodeToString(),
        texts = raw(R.raw.third_party_licenses),
        apacheLicense = raw(R.raw.apache_license_2_0).decodeToString(),
        ownLicense = raw(R.raw.mit_license_rangel_reale).decodeToString(),
    )
}

/** The libraries by the author of this app, which share one license. The plugin has no text for them. */
private val OWN_LIBRARIES = listOf("classapp", "classapp-triage", "personal-ai-shared")

/** The notice of a list of addresses inside OkHttp, which the plugin does not know. */
private val PUBLIC_SUFFIX_LIST = LibraryLicense(
    name = "Public Suffix List",
    text = "OkHttp contains a compiled copy of The Public Suffix List:\nhttps://publicsuffix.org/list/public_suffix_list.dat\n\n" +
        "It is subject to the terms of the Mozilla Public License, v. 2.0:\nhttps://mozilla.org/MPL/2.0/",
)

/**
 * Each line of [metadata] is `<offset>:<length> <name>`, a range of bytes in [texts]. Many libraries only give the
 * address of the Apache License; those get [apacheLicense] itself, so it can be read without a browser. [ownLicense] is
 * that of [OWN_LIBRARIES].
 */
internal fun parseLicenses(
    metadata: String,
    texts: ByteArray,
    apacheLicense: String,
    ownLicense: String,
): List<LibraryLicense> {
    val collected = metadata.lines().filter { it.isNotBlank() }.map { line ->
        val (offset, length) = line.substringBefore(' ').split(':').map { it.toInt() }
        val text = texts.decodeToString(offset, offset + length).trim()
        LibraryLicense(
            name = line.substringAfter(' ').trim(),
            text = if (APACHE_ADDRESS.matches(text)) apacheLicense.trim('\n') else text,
        )
    }.filter { it.name !in OWN_LIBRARIES }
    val own = OWN_LIBRARIES.map { LibraryLicense(it, ownLicense.trim()) }
    return (collected + own + PUBLIC_SUFFIX_LIST).distinct().sortedBy { it.name.lowercase() }
}

private val APACHE_ADDRESS = Regex("""https?://(www\.)?apache\.org/licenses/LICENSE-2\.0(\.txt|\.html)?""")
