package com.bee.assistant.bee_assistant

import android.app.Notification
import android.content.pm.PackageManager
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * Native Android NotificationListenerService for LifeMate AI (Bee).
 * Reads only permitted status-bar notification metadata granted by the user
 * through Android's Notification Access settings.
 */
class LifeMateNotificationListenerService : NotificationListenerService() {

    override fun onListenerConnected() {
        super.onListenerConnected()
        NotificationBridge.attachService(this)
    }

    override fun onListenerDisconnected() {
        NotificationBridge.attachService(null)
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        NotificationBridge.attachService(null)
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == applicationContext.packageName) return

        val source = NotificationIntelligenceFilter.sourceFromPackageName(pkg)
        Log.d(TAG, "[Stage 1-2] Received pkg=$pkg source=$source ongoing=${sbn.isOngoing}")

        val payload = extractPayload(sbn, allowGmailGroupSummary = true) ?: return
        val titleLen = (payload["title"] as? String)?.length ?: 0
        val bodyLen = (payload["body"] as? String)?.length ?: 0
        Log.d(TAG, "[Stage 3] Parsed pkg=$pkg source=$source titleLen=$titleLen bodyLen=$bodyLen")

        NotificationBridge.dispatchOrQueue(applicationContext, payload)
    }

    fun extractActiveNotifications(): List<Map<String, Any?>> {
        return try {
            val list = activeNotifications ?: return emptyList()
            list.mapNotNull { extractPayload(it, allowGmailGroupSummary = true) }
                .sortedByDescending { (it["postTime"] as? Long) ?: 0L }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun extractPayload(
        sbn: StatusBarNotification,
        allowGmailGroupSummary: Boolean
    ): Map<String, Any?>? {
        val pkg = sbn.packageName ?: return null

        // Ignore Bee's own notifications and ongoing system services.
        if (pkg == applicationContext.packageName) return null
        if (sbn.isOngoing) return null

        val notification = sbn.notification ?: return null
        val isGmail = pkg == "com.google.android.gm" || pkg == "com.google.android.gm.lite"
        val isGroupSummary = (notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0

        if (isGroupSummary) {
            // Preserve existing WhatsApp/social summary skip. For Gmail, only skip summary if
            // a non-summary child notification already exists for this group.
            if (!isGmail || !allowGmailGroupSummary || hasActiveNonSummaryChild(pkg, sbn.groupKey)) {
                Log.d(TAG, "[Stage 3] Skipped group summary pkg=$pkg")
                return null
            }
        }

        val extras = notification.extras
        val conversationTitle = extras?.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString()?.trim()
        val rawTitle = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim()
        val bigTitle = extras?.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString()?.trim()

        val preferredTitle = when {
            !conversationTitle.isNullOrEmpty() && !rawTitle.isNullOrEmpty() && conversationTitle != rawTitle ->
                "$conversationTitle · $rawTitle"
            !rawTitle.isNullOrEmpty() -> rawTitle
            !bigTitle.isNullOrEmpty() -> bigTitle
            !conversationTitle.isNullOrEmpty() -> conversationTitle
            else -> ""
        }

        val bigText = extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim()
        val text = extras?.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()
        val textLinesList = extras?.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.mapNotNull { it?.toString()?.trim() }
            ?.filter { it.isNotEmpty() }
            ?: emptyList()
        val textLines = textLinesList.takeLast(3).joinToString("\n")
        val subText = extras?.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim()
        val ticker = notification.tickerText?.toString()?.trim()

        val title: String
        val body: String

        if (isGmail) {
            val extracted = extractGmailTitleAndBody(
                preferredTitle = preferredTitle,
                text = text,
                bigText = bigText,
                textLines = textLinesList,
                subText = subText,
                ticker = ticker,
                isGroupSummary = isGroupSummary
            )
            title = extracted.first
            body = extracted.second
        } else {
            title = preferredTitle
            body = when {
                !bigText.isNullOrEmpty() -> bigText
                !text.isNullOrEmpty() -> text
                textLines.isNotEmpty() -> textLines
                !subText.isNullOrEmpty() -> subText
                !ticker.isNullOrEmpty() -> ticker
                else -> ""
            }
        }

        if (title.isEmpty() && body.isEmpty()) {
            Log.d(TAG, "[Stage 3] Skipped empty notification pkg=$pkg")
            return null
        }

        val appName = resolveAppName(pkg)
        val postTime = if (sbn.postTime > 0L) sbn.postTime else System.currentTimeMillis()
        val uniqueId = "${sbn.key}_$postTime"

        return mapOf(
            "id" to uniqueId,
            "notificationKey" to sbn.key,
            "packageName" to pkg,
            "appName" to appName,
            "title" to title,
            "body" to body,
            "subText" to (subText ?: ""),
            "category" to (notification.category ?: ""),
            "postTime" to postTime
        )
    }

    private fun hasActiveNonSummaryChild(packageName: String, groupKey: String?): Boolean {
        return try {
            val active = activeNotifications ?: return false
            active.any { other ->
                other.packageName == packageName &&
                    (groupKey == null || other.groupKey == groupKey) &&
                    ((other.notification.flags and Notification.FLAG_GROUP_SUMMARY) == 0)
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveAppName(packageName: String): String {
        KNOWN_APP_NAMES[packageName]?.let { return it }
        return try {
            val pm = applicationContext.packageManager
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getApplicationInfo(packageName, PackageManager.ApplicationInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(packageName, 0)
            }
            pm.getApplicationLabel(appInfo).toString().ifBlank { fallbackLabel(packageName) }
        } catch (_: Exception) {
            fallbackLabel(packageName)
        }
    }

    private fun fallbackLabel(packageName: String): String {
        val tail = packageName.substringAfterLast('.')
        return if (tail.isNotEmpty()) {
            tail.replaceFirstChar { it.uppercaseChar() }
        } else {
            packageName
        }
    }

    companion object {
        private const val TAG = "BeeNotifDiag"
        private val GENERIC_COUNT_REGEX = Regex(
            """^\d+\s+new\s+(?:messages?|emails?)$""",
            RegexOption.IGNORE_CASE
        )
        private val EMAIL_ADDRESS_ONLY_REGEX = Regex(
            """^[^\s@]+@[^\s@]+\.[^\s@]+$"""
        )

        /**
         * Gmail-specific extractor: preserves both email subject (EXTRA_TEXT) and
         * body preview (EXTRA_BIG_TEXT), extracts bundled InboxStyle lines when
         * present, and avoids treating the user's own account address as body text.
         */
        fun extractGmailTitleAndBody(
            preferredTitle: String,
            text: String?,
            bigText: String?,
            textLines: List<String>,
            subText: String?,
            ticker: String?,
            isGroupSummary: Boolean
        ): Pair<String, String> {
            val cleanText = text?.trim().orEmpty()
            val cleanBig = bigText?.trim().orEmpty()
            val cleanTicker = ticker?.trim().orEmpty()
            val cleanSub = subText?.trim().orEmpty()

            val textIsGenericCount = GENERIC_COUNT_REGEX.matches(cleanText) ||
                EMAIL_ADDRESS_ONLY_REGEX.matches(cleanText)
            val titleIsGenericCount = GENERIC_COUNT_REGEX.matches(preferredTitle)

            // InboxStyle / grouped summary notification with real lines
            if ((isGroupSummary || textIsGenericCount || titleIsGenericCount) && textLines.isNotEmpty()) {
                val latestLine = textLines.last()
                val title = if (titleIsGenericCount || preferredTitle.isEmpty()) "Gmail" else preferredTitle
                val body = if (textLines.size == 1) latestLine else textLines.takeLast(2).joinToString("\n")
                return Pair(title, body)
            }

            // If this is a pure generic summary with no lines or real body, drop it.
            if (isGroupSummary && cleanBig.isEmpty() && (cleanText.isEmpty() || textIsGenericCount)) {
                return Pair("", "")
            }

            // Single Gmail notification: EXTRA_TEXT is often Subject while EXTRA_BIG_TEXT is snippet.
            val combinedBody = when {
                cleanBig.isNotEmpty() && cleanText.isNotEmpty() && !textIsGenericCount -> {
                    if (cleanBig.contains(cleanText, ignoreCase = true)) {
                        cleanBig
                    } else {
                        "$cleanText — $cleanBig"
                    }
                }
                cleanBig.isNotEmpty() -> cleanBig
                cleanText.isNotEmpty() && !textIsGenericCount -> cleanText
                textLines.isNotEmpty() -> textLines.takeLast(2).joinToString("\n")
                cleanTicker.isNotEmpty() -> cleanTicker
                cleanSub.isNotEmpty() && !EMAIL_ADDRESS_ONLY_REGEX.matches(cleanSub) -> cleanSub
                else -> ""
            }

            val finalTitle = if (titleIsGenericCount && combinedBody.isNotEmpty()) {
                "Gmail"
            } else {
                preferredTitle
            }
            return Pair(finalTitle, combinedBody)
        }

        private val KNOWN_APP_NAMES = mapOf(
            "com.google.android.gm" to "Gmail",
            "com.google.android.gm.lite" to "Gmail Go",
            "com.whatsapp" to "WhatsApp",
            "com.whatsapp.w4b" to "WhatsApp Business",
            "com.instagram.android" to "Instagram",
            "com.instagram.lite" to "Instagram Lite",
            "com.facebook.katana" to "Facebook",
            "com.facebook.lite" to "Facebook Lite",
            "com.facebook.orca" to "Messenger"
        )
    }
}
