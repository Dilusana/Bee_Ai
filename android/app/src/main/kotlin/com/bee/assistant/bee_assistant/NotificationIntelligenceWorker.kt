package com.bee.assistant.bee_assistant

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import androidx.core.content.ContextCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Persistent Android WorkManager worker that analyses queued notifications
 * whenever Bee's Flutter UI is closed or the phone is locked.
 *
 * - Never depends on an active Flutter engine/screen.
 * - Never unexpectedly launches the application UI.
 * - Respects monitored app preferences, OTP/financial privacy filters, and dedupe.
 * - Posts a clean high-priority Android alert for Critical/High notifications.
 */
class NotificationIntelligenceWorker(
    appContext: Context,
    workerParams: WorkerParameters
) : Worker(appContext, workerParams) {

    override fun doWork(): Result {
        val config = BackgroundAiConfig.load(applicationContext)
        if (!config.monitoringEnabled) return Result.success()

        val pendingItems = NotificationBridge.getPendingItemsForBackground(applicationContext)
        if (pendingItems.isEmpty()) return Result.success()

        for (item in pendingItems) {
            if (item.optBoolean("aiProcessed", false)) continue

            val id = item.optString("id", "").trim()
            if (id.isEmpty()) continue

            val pkg = item.optString("packageName", "")
            val appName = item.optString("appName", "Notification")
            val title = item.optString("title", "").trim()
            val body = item.optString("body", "").trim()
            val source = NotificationIntelligenceFilter.sourceFromPackageName(pkg)

            if (!config.isSourceMonitored(source)) {
                NotificationBridge.removePendingItem(applicationContext, id)
                continue
            }

            val originalText = when {
                title.isNotEmpty() && body.isNotEmpty() -> "$title: $body"
                body.isNotEmpty() -> body
                else -> title
            }
            val nowMillis = System.currentTimeMillis()
            val nowIso = NotificationIntelligenceFilter.formatIsoDateTime(nowMillis)

            val intelligence: JSONObject = when {
                NotificationIntelligenceFilter.isSensitiveContent("$title $body") -> {
                    NotificationIntelligenceFilter.buildSensitiveJson(originalText, nowIso)
                }

                config.ignoreLowPrioritySocial &&
                    NotificationIntelligenceFilter.isLowValueSocialNoise(source, title, body) -> {
                    NotificationIntelligenceFilter.buildLowPrioritySocialJson(
                        appName = appName,
                        originalText = originalText,
                        body = body,
                        nowIso = nowIso
                    )
                }

                config.aiEnabled && config.claudeApiKey.isNotBlank() && isNetworkAvailable() -> {
                    callClaudeApi(
                        apiKey = config.claudeApiKey,
                        appName = appName,
                        packageName = pkg,
                        title = title,
                        body = body,
                        originalText = originalText,
                        nowMillis = nowMillis
                    ) ?: NotificationIntelligenceFilter.buildFallbackJson(
                        source = source,
                        title = title,
                        body = body,
                        originalText = originalText,
                        nowMillis = nowMillis,
                        status = "failed",
                        errorMessage = "Claude API unavailable in background"
                    )
                }

                else -> {
                    NotificationIntelligenceFilter.buildFallbackJson(
                        source = source,
                        title = title,
                        body = body,
                        originalText = originalText,
                        nowMillis = nowMillis,
                        status = "fallback",
                        errorMessage = if (!isNetworkAvailable()) {
                            "Internet unavailable during background analysis"
                        } else {
                            "Local background analysis used"
                        }
                    )
                }
            }

            NotificationBridge.updatePendingItemIntelligence(
                context = applicationContext,
                id = id,
                intelligence = intelligence
            )

            val priority = intelligence.optString("priority", "medium").lowercase(Locale.US)
            val isImportant = priority == "critical" || priority == "high"
            val isPrivate = intelligence.optString("processingStatus") == "skippedSensitive"

            // Show an Android alert when Bee is not in foreground (closed, in another app, or phone locked)
            // and the notification is High/Critical.
            if (isImportant && !isPrivate && !NotificationBridge.isAppInForeground()) {
                postImportantAlertNotification(
                    id = id,
                    appName = appName,
                    priority = priority,
                    intelligence = intelligence
                )
            }
        }

        return Result.success()
    }

    private fun callClaudeApi(
        apiKey: String,
        appName: String,
        packageName: String,
        title: String,
        body: String,
        originalText: String,
        nowMillis: Long
    ): JSONObject? {
        var connection: HttpURLConnection? = null
        return try {
            val url = URL(CLAUDE_ENDPOINT)
            connection = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 15000
                readTimeout = 15000
                doOutput = true
                setRequestProperty("x-api-key", apiKey)
                setRequestProperty("anthropic-version", "2023-06-01")
                setRequestProperty("content-type", "application/json")
            }

            val dateStr = SimpleDateFormat("EEEE, yyyy-MM-dd HH:mm", Locale.US).format(Date(nowMillis))
            val trimmedBody = body.take(1200)
            val userPrompt = """
Current local context: $dateStr
Source app: $appName ($packageName)
Title: ${title.take(200)}
Body: $trimmedBody

Return ONLY a valid JSON object matching the required schema.
            """.trimIndent()

            val requestJson = JSONObject().apply {
                put("model", CLAUDE_MODEL)
                put("max_tokens", 600)
                put("temperature", 0.0)
                put("system", SYSTEM_PROMPT)
                put(
                    "messages",
                    JSONArray().put(
                        JSONObject().apply {
                            put("role", "user")
                            put("content", userPrompt)
                        }
                    )
                )
            }

            OutputStreamWriter(connection.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(requestJson.toString())
                writer.flush()
            }

            val code = connection.responseCode
            if (code !in 200..299) return null

            val responseBody = BufferedReader(
                InputStreamReader(connection.inputStream, Charsets.UTF_8)
            ).use { it.readText() }

            NotificationIntelligenceFilter.parseClaudeResponse(
                responseBody = responseBody,
                originalText = originalText,
                nowMillis = nowMillis
            )
        } catch (_: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun postImportantAlertNotification(
        id: String,
        appName: String,
        priority: String,
        intelligence: JSONObject
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                applicationContext,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        val manager = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE)
            as? NotificationManager ?: return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                ALERT_CHANNEL_ID,
                "Bee AI Priority Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Important meetings, deadlines, and urgent alerts detected by Bee in the background"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
        }

        val priorityLabel = priority.replaceFirstChar { it.uppercaseChar() }
        val category = intelligence.optString("category", "Important")
        val summary = intelligence.optString("shortSummary", "Important notification from $appName")
        val suggestedAction = intelligence.optString("suggestedAction", "")
        val contentText = if (suggestedAction.isNotBlank()) "$summary · $suggestedAction" else summary

        // Opens Bee ONLY when the user taps the notification or "Talk to Bee" action (never auto-launches).
        val tapIntent = Intent(applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(NotificationBridge.EXTRA_SOURCE_NOTIFICATION_ID, id)
            putExtra(NotificationBridge.EXTRA_ACTION_TALK_TO_BEE, true)
        }
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            id.hashCode(),
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val talkActionIntent = Intent(applicationContext, MainActivity::class.java).apply {
            setAction("com.bee.assistant.ACTION_TALK_TO_BEE")
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(NotificationBridge.EXTRA_SOURCE_NOTIFICATION_ID, id)
            putExtra(NotificationBridge.EXTRA_ACTION_TALK_TO_BEE, true)
        }
        val talkPendingIntent = PendingIntent.getActivity(
            applicationContext,
            id.hashCode() + 17,
            talkActionIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(applicationContext, ALERT_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(applicationContext)
        }

        val talkAction = Notification.Action.Builder(
            null,
            "Talk to Bee",
            talkPendingIntent
        ).build()

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Bee ($priorityLabel · $category)")
            .setContentText(contentText)
            .setStyle(Notification.BigTextStyle().bigText(contentText))
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(pendingIntent)
            .addAction(talkAction)
            .build()

        val notifId = 50000 + (id.hashCode() and 0x7FFF)
        manager.notify(notifId, notification)
    }

    private fun isNetworkAvailable(): Boolean {
        return try {
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE)
                as? ConnectivityManager ?: return false
            val network = cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(network) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        } catch (_: Exception) {
            false
        }
    }

    companion object {
        private const val UNIQUE_WORK_NAME = "bee_notification_intelligence_work"
        private const val ALERT_CHANNEL_ID = "bee_ai_alerts_channel"
        private const val CLAUDE_ENDPOINT = "https://api.anthropic.com/v1/messages"
        private const val CLAUDE_MODEL = "claude-haiku-4-5-20251001"

        private const val SYSTEM_PROMPT = """
You are Bee (LifeMate AI), an intelligent mobile notification analyst.
Return ONLY a single valid JSON object with keys:
category (Meetings|Appointments|Work|University|Assignment deadlines|Payments and bills|Travel|Family and personal|Urgent messages|Social media|General notifications),
priority (Critical|High|Medium|Low),
short_summary (concise max 120 chars), extracted_date (YYYY-MM-DD or null), extracted_time (HH:mm or null),
is_date_time_clear (boolean), suggested_action, suggested_reminder_title (string or null),
reminder_recommended (boolean), voice_announcement_recommended (boolean), confidence_score (0.0-1.0).
Do not echo the full email body. Never invent missing dates or times.
"""

        fun enqueue(context: Context) {
            try {
                val request = OneTimeWorkRequestBuilder<NotificationIntelligenceWorker>()
                    .build()
                WorkManager.getInstance(context).enqueueUniqueWork(
                    UNIQUE_WORK_NAME,
                    ExistingWorkPolicy.APPEND_OR_REPLACE,
                    request
                )
            } catch (_: Exception) {
                // Keep background scheduling safe on constrained devices.
            }
        }
    }
}
