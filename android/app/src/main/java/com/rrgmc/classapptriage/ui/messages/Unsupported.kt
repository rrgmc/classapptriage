package com.rrgmc.classapptriage.ui.messages

import androidx.annotation.StringRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ListAlt
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.Event
import androidx.compose.material.icons.outlined.Paid
import androidx.compose.ui.graphics.vector.ImageVector
import com.rrgmc.classapp.Message
import com.rrgmc.classapptriage.R

/**
 * Interactive items attached to a message that this app doesn't show
 * (classapp-lib docs/API.md §10.2). Reports are shown, so they are not listed here; polls
 * are listed for when they can't be loaded.
 */
enum class UnsupportedContent(
    @StringRes val label: Int,
    val icon: ImageVector,
    @StringRes val body: Int = R.string.detail_unsupported_body,
) {
    SURVEY(R.string.row_surveys, Icons.Outlined.BarChart, R.string.poll_load_failed),
    FORM(R.string.row_forms, Icons.Outlined.ListAlt),
    COMMITMENT(R.string.row_commitments, Icons.Outlined.Event),
    CHARGE(R.string.row_charges, Icons.Outlined.Paid),
}

/**
 * The unsupported items of [m], from the list's counts; empty when unknown.
 * Polls are left out when [pollsShown].
 */
fun unsupportedContent(m: Message?, pollsShown: Boolean = false): List<UnsupportedContent> = buildList {
    if (m == null) return@buildList
    if (m.surveysCount > 0 && !pollsShown) add(UnsupportedContent.SURVEY)
    if (m.formsCount > 0) add(UnsupportedContent.FORM)
    if (m.commitmentsCount > 0) add(UnsupportedContent.COMMITMENT)
    if (m.chargesCount > 0) add(UnsupportedContent.CHARGE)
}
