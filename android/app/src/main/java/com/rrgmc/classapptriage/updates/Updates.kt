package com.rrgmc.classapptriage.updates

import com.rangelreale.updatecheck.ManifestException
import com.rangelreale.updatecheck.Trigger
import com.rangelreale.updatecheck.Update
import com.rangelreale.updatecheck.UpdateCheckState
import com.rangelreale.updatecheck.UpdateManifest
import com.rangelreale.updatecheck.UpdatePlatform
import com.rangelreale.updatecheck.evaluate
import com.rangelreale.updatecheck.isDue
import com.rangelreale.updatecheck.parseManifest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.io.IOException
import java.time.Instant

/** What the app remembers about its newer versions. */
data class StoredUpdates(
    val check: UpdateCheckState = UpdateCheckState(),
    /** The text of the last manifest, so that a newer version is still known after a restart. */
    val manifest: String? = null,
)

/** Keeps [StoredUpdates] between two starts. */
interface UpdateStore {
    fun load(): StoredUpdates
    fun save(updates: StoredUpdates)
}

data class UpdatesState(
    /** Whether the app looks for newer versions. */
    val enabled: Boolean,
    /** The newest version that is known, when it is newer than this one. Null while the check is off. */
    val newest: Update? = null,
    /** [newest], until the user has answered the notice about it. */
    val announced: Update? = null,
)

/**
 * Tells when a newer version of the app is out. The browser downloads it. A
 * check that fails says nothing.
 *
 * Call it from the thread of [scope], which has only one.
 */
class Updates(
    private val scope: CoroutineScope,
    private val store: UpdateStore,
    val currentVersion: String,
    private val now: () -> Instant = Instant::now,
    /** The text of the latest release's update.json. Throws an [IOException]. */
    private val fetch: suspend () -> String,
) {
    /** A build without a release version, such as a debug build, has nothing to compare. */
    val canCheck = !currentVersion.startsWith("0.0.0")

    private var stored = store.load()
    private var manifest = stored.manifest?.let(::readManifest)
    private var checking = false

    private val _state = MutableStateFlow(currentState())
    val state: StateFlow<UpdatesState> = _state.asStateFlow()

    /** Looks for a newer version when a day has passed since the last time. */
    fun checkIfDue() {
        if (!canCheck || checking || !isDue(stored.check, now(), Trigger.AUTOMATIC)) return
        checking = true
        // Before the request, so that a device without a connection does not ask at each start.
        change(stored.copy(check = stored.check.copy(lastCheck = now())))
        scope.launch {
            try {
                val text = fetch()
                val read = readManifest(text) ?: return@launch
                manifest = read
                change(stored.copy(manifest = text))
            } catch (_: IOException) {
                // The next check is a day later.
            } finally {
                checking = false
            }
        }
    }

    fun setEnabled(on: Boolean) {
        change(stored.copy(check = stored.check.copy(enabled = on)))
        checkIfDue()
    }

    /** The user has answered the notice. It does not come again for this version. */
    fun dismiss() {
        val version = state.value.newest?.version ?: return
        change(stored.copy(check = stored.check.copy(skippedVersion = version)))
    }

    private fun change(updates: StoredUpdates) {
        stored = updates
        store.save(updates)
        _state.value = currentState()
    }

    private fun currentState() = UpdatesState(
        enabled = stored.check.enabled,
        newest = update(Trigger.MANUAL),
        announced = update(Trigger.AUTOMATIC),
    )

    /** The version to offer. Only an automatic trigger leaves out the one that the user dismissed. */
    private fun update(trigger: Trigger): Update? {
        val known = manifest ?: return null
        if (!canCheck || !stored.check.enabled) return null
        return evaluate(known, currentVersion, stored.check, trigger, UpdatePlatform.current())
    }

    private fun readManifest(text: String): UpdateManifest? = try {
        parseManifest(text)
    } catch (_: ManifestException) {
        null
    }

    companion object {
        /** For the demo and for copies from Google Play: it looks for nothing and stores nothing. */
        fun never(scope: CoroutineScope): Updates {
            val store = object : UpdateStore {
                override fun load() = StoredUpdates()
                override fun save(updates: StoredUpdates) = Unit
            }
            return Updates(scope, store, currentVersion = "0.0.0") { throw IOException("This copy looks for no updates") }
        }
    }
}
