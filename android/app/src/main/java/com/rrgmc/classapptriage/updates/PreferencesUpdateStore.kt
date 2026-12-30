package com.rrgmc.classapptriage.updates

import android.content.Context
import androidx.core.content.edit
import com.rangelreale.updatecheck.UpdateCheckState
import java.time.Instant

/** Keeps the state in preferences of its own. A logout does not clear them. */
class PreferencesUpdateStore(context: Context) : UpdateStore {
    private val prefs = context.getSharedPreferences("updates", Context.MODE_PRIVATE)

    override fun load() = StoredUpdates(
        check = UpdateCheckState(
            enabled = prefs.getBoolean(KEY_ENABLED, true),
            lastCheck = prefs.getLong(KEY_LAST_CHECK, 0).takeIf { it != 0L }?.let(Instant::ofEpochMilli),
            skippedVersion = prefs.getString(KEY_SKIPPED, null),
        ),
        manifest = prefs.getString(KEY_MANIFEST, null),
    )

    override fun save(updates: StoredUpdates) = prefs.edit {
        putBoolean(KEY_ENABLED, updates.check.enabled)
        putLong(KEY_LAST_CHECK, updates.check.lastCheck?.toEpochMilli() ?: 0)
        putString(KEY_SKIPPED, updates.check.skippedVersion)
        putString(KEY_MANIFEST, updates.manifest)
    }

    private companion object {
        const val KEY_ENABLED = "enabled"
        const val KEY_LAST_CHECK = "last_check"
        const val KEY_SKIPPED = "skipped_version"
        const val KEY_MANIFEST = "manifest"
    }
}
