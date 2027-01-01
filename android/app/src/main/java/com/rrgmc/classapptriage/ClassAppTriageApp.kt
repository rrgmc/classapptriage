package com.rrgmc.classapptriage

import android.app.Application
import android.content.Intent
import android.content.res.Resources
import androidx.core.net.toUri
import coil3.imageLoader
import com.rrgmc.classapp.ClassAppClient
import com.rrgmc.classapptriage.data.MemorySessionStore
import com.rrgmc.classapptriage.data.RulesStore
import com.rrgmc.classapptriage.data.Session
import com.rrgmc.classapptriage.data.SessionClient
import com.rrgmc.classapptriage.data.SessionStore
import com.rrgmc.classapptriage.data.SettingsStore
import com.rrgmc.classapptriage.data.TokenStore
import com.rrgmc.classapptriage.data.demoClient
import com.rrgmc.classapptriage.data.newClient
import com.rrgmc.classapptriage.demo.Demo
import com.rrgmc.classapptriage.demo.DemoMode
import com.rrgmc.classapptriage.demo.DemoServer
import com.rrgmc.classapptriage.notify.ImportantNotifier
import com.rrgmc.classapptriage.notify.NotifyState
import com.rrgmc.classapptriage.share.MessageSharer
import com.rrgmc.classapptriage.updates.InstallSource
import com.rrgmc.classapptriage.updates.ManifestSource
import com.rrgmc.classapptriage.updates.PreferencesUpdateStore
import com.rrgmc.classapptriage.updates.Updates
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.TimeZone

/**
 * Manual dependency container shared by the view models. With [demo] it has
 * invented messages and its own settings, and never connects to anything.
 */
class AppContainer(
    private val app: Application,
    val demo: DemoMode? = null,
    /** Opens the demo from the sign-in screen. */
    val startDemo: () -> Unit = {},
) {
    val tokenStore: SessionStore = if (demo == null) TokenStore(app) else MemorySessionStore(Session("demo"))
    val rulesStore = if (demo == null) RulesStore(app) else RulesStore(app, Demo.RULES_FILE)
    val settings = if (demo == null) SettingsStore(app) else SettingsStore(app, Demo.SETTINGS)
    val notifyState = if (demo == null) NotifyState(app) else NotifyState(app, Demo.NOTIFY)
    val sharer = if (demo == null) MessageSharer(app) else MessageSharer(app, demo.server.httpClient)
    val updates = if (demo == null && !InstallSource.isGooglePlay(app)) {
        Updates(
            scope = MainScope(),
            store = PreferencesUpdateStore(app),
            currentVersion = BuildConfig.VERSION_NAME,
            fetch = ManifestSource(BuildConfig.VERSION_NAME)::fetch,
        )
    } else {
        Updates.never(MainScope())
    }

    /** Resources in the current app language, for view-model messages. */
    val res: Resources get() = app.resources

    /**
     * An unauthenticated client for the login flow. The API locale follows the
     * app language so server messages match the UI; the time zone follows the
     * device.
     */
    val loginClient: ClassAppClient
        get() = newClient(token = null, apiLocale(), tzOffsetMinutes())

    private val sessionClient =
        if (demo == null) SessionClient()
        else SessionClient { token, locale, tzOffset -> demoClient(demo.server, token, locale, tzOffset) }

    /** The client for the current session, or null when logged out. */
    fun client(): ClassAppClient? =
        tokenStore.session.value?.let { sessionClient.get(it.accessToken, apiLocale(), tzOffsetMinutes()) }

    /** Opens an address in another app. A file of the demo is handed over as a file. */
    fun viewIntent(uri: String, mimetype: String? = null): Intent {
        demo?.server?.file(uri)?.let { (name, bytes) -> return sharer.viewIntent(name, bytes, DemoServer.mimeType(name)) }
        val intent = Intent(Intent.ACTION_VIEW)
        return if (mimetype.isNullOrBlank()) intent.setData(uri.toUri()) else intent.setDataAndType(uri.toUri(), mimetype)
    }

    private val cleanup = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val _sessionExpired = MutableStateFlow(false)

    /** True after the server rejected the stored token, until the next login. */
    val sessionExpired: StateFlow<Boolean> = _sessionExpired.asStateFlow()

    /**
     * Stores the token from a successful login. The login form is only shown
     * while no token is stored. The selected inbox is kept when the same
     * account logs in again.
     */
    fun login(session: Session) {
        if (!settings.lastLogin.equals(session.login, ignoreCase = true)) settings.selectEntity(null)
        settings.lastLogin = session.login
        _sessionExpired.value = false
        tokenStore.save(session)
        if (settings.notifyImportant.value) ImportantNotifier.schedule(app)
    }

    /** Turns the hourly Important-message check on or off. */
    fun setNotifyImportant(on: Boolean) {
        settings.setNotifyImportant(on)
        // The demo has a check of its own, and no hourly one.
        if (demo != null) return
        if (on) {
            ImportantNotifier.schedule(app)
        } else {
            ImportantNotifier.cancel(app)
            notifyState.clear()
        }
    }

    fun apiLocale(): String =
        if (res.configuration.locales[0].language == "pt") "pt" else "en"

    private fun tzOffsetMinutes(): Int = TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 60_000

    /** Explicit logout: forgets the token, the selected inbox and shared files. Rules are kept. */
    fun logout() {
        if (demo != null) return demo.exit()
        tokenStore.clear()
        settings.selectEntity(null)
        ImportantNotifier.cancel(app)
        notifyState.clear()
        sharer.clear()
        clearPictures()
    }

    /** Deletes the pictures that were shown, which can be those of children. */
    private fun clearPictures() {
        val loader = app.imageLoader
        loader.memoryCache?.clear()
        cleanup.launch { loader.diskCache?.clear() }
    }

    /**
     * The server rejected the stored token (HTTP 401): drop it so the login
     * form is shown, but keep the selected inbox for the same account.
     */
    fun sessionExpired() {
        _sessionExpired.value = true
        tokenStore.clear()
    }
}

class ClassAppTriageApp : Application() {
    /** The container of the real account, also while the demo runs. */
    lateinit var container: AppContainer
        private set

    private lateinit var _shown: MutableStateFlow<AppContainer>

    /** What the screens show: [container], or that of the demo. */
    val shown: StateFlow<AppContainer> get() = _shown.asStateFlow()
    private var demo: Demo? = null

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this, startDemo = ::startDemo)
        _shown = MutableStateFlow(container)
        ImportantNotifier.ensureChannel(this)
        if (container.settings.notifyImportant.value && container.tokenStore.session.value != null) {
            ImportantNotifier.schedule(this)
        }
        if (container.settings.inDemo) startDemo()
    }

    /** Only a person who is logged out can start the demo, so it never hides real messages. */
    private fun startDemo() {
        if (demo != null || container.tokenStore.session.value != null) return
        container.settings.inDemo = true
        demo = Demo(this, exit = ::exitDemo).also { _shown.value = it.container }
    }

    private fun exitDemo() {
        val ended = demo ?: return
        demo = null
        container.settings.inDemo = false
        // The screens let go of the demo before its data goes away.
        _shown.value = container
        ended.stop()
    }
}
