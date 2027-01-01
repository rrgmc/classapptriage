package com.rrgmc.classapptriage.notify

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.rrgmc.classapp.MessageFolder
import com.rrgmc.classapp.UnauthorizedException
import com.rrgmc.classapptriage.AppContainer
import com.rrgmc.classapptriage.ClassAppTriageApp
import kotlinx.coroutines.CancellationException

/** The hourly check. The demo has its own, so this is only for the real account. */
class ImportantCheckWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val container = (applicationContext as ClassAppTriageApp).container
        val done = checkImportant(applicationContext, container)
        return if (done || runAttemptCount >= MAX_RETRIES) Result.success() else Result.retry()
    }

    private companion object {
        const val MAX_RETRIES = 3
    }
}

private const val PAGE_SIZE = 50

/**
 * Fetches one page of the unread folder of the selected inbox and notifies the
 * Important messages not seen by the previous check. The first check of an
 * inbox only records what is already unread, so enabling notifications does
 * not flood the shade with old messages. Returns false when it is worth another
 * try.
 */
suspend fun checkImportant(context: Context, container: AppContainer): Boolean {
    if (!container.settings.notifyImportant.value) return true
    val client = container.client() ?: return true
    val entityId = container.settings.entity.value?.id ?: return true
    val unread = try {
        client.messagesPage(entityId, limit = PAGE_SIZE, folder = MessageFolder.UNREAD).messages
    } catch (e: UnauthorizedException) {
        container.sessionExpired()
        return true
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        return false
    }
    val unreadIds = unread.mapTo(HashSet()) { it.id }
    val seen = container.notifyState.seen(entityId)
    if (seen != null) {
        ImportantNotifier.cancelRead(context, unreadIds)
        ImportantNotifier.show(context, newImportant(unread, container.rulesStore.config.value, entityId, seen))
    }
    container.notifyState.save(entityId, unreadIds)
    return true
}
