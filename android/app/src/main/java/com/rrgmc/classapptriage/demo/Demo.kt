package com.rrgmc.classapptriage.demo

import android.content.Context
import androidx.core.app.NotificationManagerCompat
import coil3.ImageLoader
import coil3.SingletonImageLoader
import coil3.annotation.DelicateCoilApi
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import com.rrgmc.classapptriage.AppContainer
import com.rrgmc.classapptriage.ClassAppTriageApp
import com.rrgmc.classapptriage.data.SelectedEntity
import com.rrgmc.classapptriage.notify.checkImportant
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File

/**
 * The app with invented messages, which a person without an account can try.
 * It has a server in memory, and its own settings and rules, so it never
 * connects to ClassApp and leaves the real settings alone.
 */
class Demo(private val app: ClassAppTriageApp, exit: () -> Unit) {
    private val scope = MainScope()
    private val content = DemoContent.parse(app.assets.open("demo/content.json").bufferedReader().use { it.readText() })
    private val server = DemoServer(content, ::readFile)
    val container: AppContainer

    init {
        // Every demo starts with the same messages, whatever the last one left.
        removeData()
        container = AppContainer(app, DemoMode(server, exit))
        val inbox = content.inbox(container.apiLocale())
        container.settings.selectEntity(SelectedEntity(inbox.id, inbox.name))
        container.rulesStore.save(content.rules)
        showPicturesOfTheDemo()
        scope.launch {
            // The first check only records what is unread already.
            checkImportant(app, container)
            delay(NEWS_DELAY_MILLIS)
            server.addNews(inbox.id)
            checkImportant(app, container)
        }
    }

    /** Ends everything that runs, and deletes the data. */
    @OptIn(DelicateCoilApi::class)
    fun stop() {
        scope.cancel()
        SingletonImageLoader.reset()
        NotificationManagerCompat.from(app).cancelAll()
        container.sharer.clear()
        removeData()
    }

    private fun readFile(name: String): ByteArray? =
        // A name never leaves the folder.
        if ('/' in name || name !in app.assets.list("demo").orEmpty()) null else app.assets.open("demo/$name").use { it.readBytes() }

    /** The pictures of the app come from the singleton. This one keeps nothing on the device. */
    @OptIn(DelicateCoilApi::class)
    private fun showPicturesOfTheDemo() {
        val loader = ImageLoader.Builder(app)
            .components { add(OkHttpNetworkFetcherFactory(callFactory = { server.httpClient })) }
            .diskCache(null)
            .build()
        SingletonImageLoader.setUnsafe(loader)
    }

    private fun removeData() {
        PREFERENCES.forEach(app::deleteSharedPreferences)
        File(app.filesDir, RULES_FILE).delete()
    }

    companion object {
        private const val NEWS_DELAY_MILLIS = 30_000L
        const val SETTINGS = "demo_settings"
        const val NOTIFY = "demo_notify"
        const val RULES_FILE = "demo_rules.json"
        private val PREFERENCES = listOf(SETTINGS, NOTIFY)

        /**
         * A login that opens the demo from the sign-in form, for a form that asks
         * for one, such as that of a store. It is no account: nothing is sent.
         */
        fun isLogin(login: String, password: String): Boolean =
            login.trim().equals("demo", ignoreCase = true) && password == "demo"
    }
}

/** What an [AppContainer] of the demo has instead of ClassApp. */
class DemoMode(val server: DemoServer, val exit: () -> Unit)
