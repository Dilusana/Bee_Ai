package com.bee.assistant.bee_assistant

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import java.lang.ref.WeakReference

/**
 * Thread-safe bridge between [LifeMateNotificationListenerService],
 * [NotificationIntelligenceWorker], and Flutter's [MainActivity] channels.
 *
 * When the Flutter UI is attached, notifications stream live over [EventChannel].
 * When the Flutter UI is closed (or phone locked), eligible notifications are
 * deduplicated, saved in SharedPreferences, and handed off to Android WorkManager
 * for persistent background AI intelligence without launching the app.
 */
object NotificationBridge {
    const val METHOD_CHANNEL = "com.bee.assistant/notification_monitor_methods"
    const val EVENT_CHANNEL = "com.bee.assistant/notification_monitor_events"
    const val EXTRA_SOURCE_NOTIFICATION_ID = "source_notification_id"
    const val EXTRA_ACTION_TALK_TO_BEE = "action_talk_to_bee"

    private const val PREFS_NAME = "lifemate_notif_monitor_prefs"
    private const val KEY_PENDING = "pending_events_v1"
    private const val KEY_RECENT_SIGNATURES = "recent_signatures_v1"
    private const val MAX_PENDING = 60
    private const val MAX_SIGNATURES = 100

    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var isAppForeground: Boolean = false

    @Volatile
    private var serviceRef: WeakReference<LifeMateNotificationListenerService>? = null

    @Volatile
    private var pendingTalkToBeeNotificationId: String? = null

    fun setAppForeground(foreground: Boolean) {
        isAppForeground = foreground
    }

    fun isAppInForeground(): Boolean = isAppForeground && isFlutterAttached()

    fun setPendingTalkToBeeNotification(notificationId: String?) {
        if (notificationId.isNullOrBlank()) return
        synchronized(lock) {
            pendingTalkToBeeNotificationId = notificationId
        }
    }

    fun consumePendingTalkToBeeNotification(): String? {
        synchronized(lock) {
            val id = pendingTalkToBeeNotificationId
            pendingTalkToBeeNotificationId = null
            return id
        }
    }

    fun getDeviceAudioAndLockState(context: Context): Map<String, Any> {
        val isLocked = try {
            val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.isKeyguardLocked ?: false
        } catch (_: Exception) {
            false
        }

        val isSilentOrVibrate = try {
            val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            val ringer = am?.ringerMode ?: AudioManager.RINGER_MODE_NORMAL
            ringer != AudioManager.RINGER_MODE_NORMAL
        } catch (_: Exception) {
            false
        }

        val isDnd = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                val filter = nm?.currentInterruptionFilter ?: NotificationManager.INTERRUPTION_FILTER_ALL
                filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                    filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }

        return mapOf(
            "isDeviceLocked" to isLocked,
            "isSilentOrVibrate" to isSilentOrVibrate,
            "isDoNotDisturbActive" to isDnd
        )
    }

    fun attachEventSink(sink: EventChannel.EventSink?) {
        synchronized(lock) {
            eventSink = sink
        }
    }

    fun isFlutterAttached(): Boolean = synchronized(lock) { eventSink != null }

    fun attachService(service: LifeMateNotificationListenerService?) {
        serviceRef = if (service != null) WeakReference(service) else null
    }

    fun isServiceConnected(): Boolean = serviceRef?.get() != null

    fun getActiveNotifications(): List<Map<String, Any?>> {
        val service = serviceRef?.get() ?: return emptyList()
        return service.extractActiveNotifications()
    }

    fun isNotificationAccessGranted(context: Context): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        if (enabled.isBlank()) return false

        val component = ComponentName(context, LifeMateNotificationListenerService::class.java)
        val fullFlat = component.flattenToString()
        val shortFlat = component.flattenToShortString()

        return enabled.split(":").any { entry ->
            val trimmed = entry.trim()
            trimmed.equals(fullFlat, ignoreCase = true) ||
                trimmed.equals(shortFlat, ignoreCase = true)
        }
    }

    fun dispatchOrQueue(context: Context, payload: Map<String, Any?>) {
        val currentSink = synchronized(lock) { eventSink }
        if (currentSink != null && isAppForeground) {
            mainHandler.post {
                try {
                    currentSink.success(payload)
                } catch (_: Exception) {
                    enqueueForBackgroundProcessing(context, payload)
                }
            }
        } else {
            // Bee is closed, in another app, or phone is locked -> run persistent WorkManager pipeline.
            enqueueForBackgroundProcessing(context, payload)
        }
    }

    fun drainPendingNotifications(context: Context): List<Map<String, Any?>> {
        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING, null) ?: return emptyList()
            prefs.edit().remove(KEY_PENDING).apply()

            return try {
                val arr = JSONArray(raw)
                val results = mutableListOf<Map<String, Any?>>()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    results.add(jsonObjectToMap(obj))
                }
                results
            } catch (_: Exception) {
                emptyList()
            }
        }
    }

    fun getPendingItemsForBackground(context: Context): List<JSONObject> {
        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING, null) ?: return emptyList()
            return try {
                val arr = JSONArray(raw)
                val items = mutableListOf<JSONObject>()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    items.add(JSONObject(obj.toString()))
                }
                items
            } catch (_: Exception) {
                emptyList()
            }
        }
    }

    fun updatePendingItemIntelligence(
        context: Context,
        id: String,
        intelligence: JSONObject
    ) {
        synchronized(lock) {
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_PENDING, null) ?: return
                val arr = JSONArray(raw)
                var updated = false
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    if (obj.optString("id") == id) {
                        obj.put("aiProcessed", true)
                        obj.put("intelligence", intelligence)
                        updated = true
                        break
                    }
                }
                if (updated) {
                    prefs.edit().putString(KEY_PENDING, arr.toString()).apply()
                }
            } catch (_: Exception) {
                // Keep background queue updates safe.
            }
        }
    }

    fun removePendingItem(context: Context, id: String) {
        synchronized(lock) {
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_PENDING, null) ?: return
                val arr = JSONArray(raw)
                val next = JSONArray()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    if (obj.optString("id") != id) {
                        next.put(obj)
                    }
                }
                prefs.edit().putString(KEY_PENDING, next.toString()).apply()
            } catch (_: Exception) {
            }
        }
    }

    private fun enqueueForBackgroundProcessing(
        context: Context,
        payload: Map<String, Any?>
    ) {
        val config = BackgroundAiConfig.load(context)
        if (!config.monitoringEnabled) return

        val pkg = (payload["packageName"] as? String).orEmpty()
        val source = NotificationIntelligenceFilter.sourceFromPackageName(pkg)
        if (!config.isSourceMonitored(source)) return

        val enqueued = enqueuePending(context, payload)
        if (enqueued) {
            NotificationIntelligenceWorker.enqueue(context)
        }
    }

    private fun enqueuePending(context: Context, payload: Map<String, Any?>): Boolean {
        synchronized(lock) {
            return try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val signature = buildSignature(payload)
                val recentRaw = prefs.getString(KEY_RECENT_SIGNATURES, null)
                val recentArr = if (!recentRaw.isNullOrEmpty()) JSONArray(recentRaw) else JSONArray()
                for (i in 0 until recentArr.length()) {
                    if (recentArr.optString(i) == signature) {
                        return false
                    }
                }

                recentArr.put(signature)
                val trimmedSigs = JSONArray()
                val sigStart = (recentArr.length() - MAX_SIGNATURES).coerceAtLeast(0)
                for (i in sigStart until recentArr.length()) {
                    trimmedSigs.put(recentArr.get(i))
                }

                val existingRaw = prefs.getString(KEY_PENDING, null)
                val arr = if (!existingRaw.isNullOrEmpty()) {
                    JSONArray(existingRaw)
                } else {
                    JSONArray()
                }
                val itemJson = JSONObject(payload).apply {
                    put("aiProcessed", false)
                }
                arr.put(itemJson)

                val trimmed = JSONArray()
                val startIndex = (arr.length() - MAX_PENDING).coerceAtLeast(0)
                for (i in startIndex until arr.length()) {
                    trimmed.put(arr.get(i))
                }
                prefs.edit()
                    .putString(KEY_PENDING, trimmed.toString())
                    .putString(KEY_RECENT_SIGNATURES, trimmedSigs.toString())
                    .apply()
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun buildSignature(payload: Map<String, Any?>): String {
        val pkg = (payload["packageName"] as? String).orEmpty()
        val title = (payload["title"] as? String).orEmpty().trim()
        val body = (payload["body"] as? String).orEmpty().trim()
        val postTime = (payload["postTime"] as? Number)?.toLong() ?: 0L
        // Deduplicate identical alerts arriving within the same 15-second window.
        val bucket = postTime / 15000L
        return "$pkg|$title|$body|$bucket"
    }

    private fun jsonObjectToMap(obj: JSONObject): Map<String, Any?> {
        val map = mutableMapOf<String, Any?>()
        val keys = obj.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            val value = obj.opt(key)
            map[key] = jsonValueToDart(value)
        }
        return map
    }

    private fun jsonValueToDart(value: Any?): Any? {
        return when (value) {
            null, JSONObject.NULL -> null
            is JSONObject -> jsonObjectToMap(value)
            is JSONArray -> {
                val list = mutableListOf<Any?>()
                for (i in 0 until value.length()) {
                    list.add(jsonValueToDart(value.opt(i)))
                }
                list
            }
            else -> value
        }
    }
}
