package com.bee.assistant.bee_assistant

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

data class BackgroundAiSettings(
    val monitoringEnabled: Boolean = true,
    val aiEnabled: Boolean = true,
    val ignoreLowPrioritySocial: Boolean = true,
    val monitoredSources: Set<String> = DEFAULT_SOURCES,
    val claudeApiKey: String = ""
) {
    fun isSourceMonitored(source: String): Boolean = monitoredSources.contains(source)

    companion object {
        val DEFAULT_SOURCES = setOf("gmail", "whatsapp", "instagram", "facebook")
    }
}

object BackgroundAiConfig {
    private const val PREFS_NAME = "lifemate_ai_config_prefs"
    private const val KEY_MONITORING_ENABLED = "monitoring_enabled"
    private const val KEY_AI_ENABLED = "ai_enabled"
    private const val KEY_IGNORE_SOCIAL = "ignore_low_priority_social"
    private const val KEY_MONITORED_SOURCES = "monitored_sources"
    private const val KEY_CLAUDE_API_KEY = "claude_api_key"

    fun save(context: Context, args: Map<String, Any?>) {
        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val editor = prefs.edit()
            (args["monitoringEnabled"] as? Boolean)?.let {
                editor.putBoolean(KEY_MONITORING_ENABLED, it)
            }
            (args["aiEnabled"] as? Boolean)?.let {
                editor.putBoolean(KEY_AI_ENABLED, it)
            }
            (args["ignoreLowPrioritySocial"] as? Boolean)?.let {
                editor.putBoolean(KEY_IGNORE_SOCIAL, it)
            }
            (args["monitoredSources"] as? List<*>)?.let { list ->
                val sources = list.mapNotNull { it?.toString()?.trim() }.filter { it.isNotEmpty() }.toSet()
                editor.putStringSet(KEY_MONITORED_SOURCES, sources)
            }
            (args["claudeApiKey"] as? String)?.let {
                editor.putString(KEY_CLAUDE_API_KEY, it.trim())
            }
            editor.apply()
        } catch (_: Exception) {
            // Keep config sync safe so native bridge never crashes.
        }
    }

    fun load(context: Context): BackgroundAiSettings {
        return try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val sources = prefs.getStringSet(KEY_MONITORED_SOURCES, null)
                ?: BackgroundAiSettings.DEFAULT_SOURCES
            BackgroundAiSettings(
                monitoringEnabled = prefs.getBoolean(KEY_MONITORING_ENABLED, true),
                aiEnabled = prefs.getBoolean(KEY_AI_ENABLED, true),
                ignoreLowPrioritySocial = prefs.getBoolean(KEY_IGNORE_SOCIAL, true),
                monitoredSources = sources.toSet(),
                claudeApiKey = prefs.getString(KEY_CLAUDE_API_KEY, "") ?: ""
            )
        } catch (_: Exception) {
            BackgroundAiSettings()
        }
    }
}

/**
 * Pure Kotlin notification filtering, privacy protection, Claude JSON parsing,
 * and offline fallback classification shared by the Android WorkManager worker.
 */
object NotificationIntelligenceFilter {
    private val otpKeywordRegex = Regex(
        """\b(otp|one[- ]time\s*(?:password|passcode|code)|verification\s*code|security\s*code|2fa|two[- ]factor|auth(?:entication)?\s*code|login\s*code|passcode|cvv|cvc|pin\s*(?:code|is)|password\s*(?:reset|is|:))\b""",
        RegexOption.IGNORE_CASE
    )

    private val otpDigitsRegex = Regex(
        """\b(?:otp|pin|verification\s*code|security\s*code|auth(?:entication)?\s*code|login\s*code|passcode|one[- ]time\s*code)\b[^0-9]{0,20}\b\d{4,8}\b|\b\d{4,8}\b[^0-9]{0,20}\b(?:is your (?:otp|code|verification|passcode|pin)|verification code|security code|do not share)\b""",
        RegexOption.IGNORE_CASE
    )

    private val sensitiveFinancialRegex = Regex(
        """\b(?:\d{4}[-\s]?){3}\d{4}\b|\b(?:account\s*(?:number|no\.?)|routing\s*number|iban|swift\s*code|card\s*ending|bank\s*otp|wire\s*transfer\s*code|debit\s*card\s*pin)\b""",
        RegexOption.IGNORE_CASE
    )

    private val lowValueSocialRegex = Regex(
        """\b(liked your (?:photo|post|reel|video|comment|story)|started following you|followed you|reacted to your|poked you|suggested for you|sent a streak|viewed your story|added to their story|is live now|posted a (?:photo|reel|video))\b""",
        RegexOption.IGNORE_CASE
    )

    private val urgentOverrideRegex = Regex(
        """\b(meeting|deadline|assignment|urgent|emergency|appointment|tomorrow|invoice|bill)\b""",
        RegexOption.IGNORE_CASE
    )

    fun sourceFromPackageName(packageName: String): String {
        val pkg = packageName.trim().lowercase(Locale.US)
        return when (pkg) {
            "com.google.android.gm", "com.google.android.gm.lite" -> "gmail"
            "com.whatsapp", "com.whatsapp.w4b" -> "whatsapp"
            "com.instagram.android", "com.instagram.lite" -> "instagram"
            "com.facebook.katana", "com.facebook.lite", "com.facebook.orca" -> "facebook"
            else -> "other"
        }
    }

    fun isSensitiveContent(text: String): Boolean {
        if (text.isBlank()) return false
        return otpKeywordRegex.containsMatchIn(text) ||
            otpDigitsRegex.containsMatchIn(text) ||
            sensitiveFinancialRegex.containsMatchIn(text)
    }

    fun isLowValueSocialNoise(source: String, title: String, body: String): Boolean {
        if (source != "instagram" && source != "facebook") return false
        val combined = "$title $body".trim()
        if (urgentOverrideRegex.containsMatchIn(combined)) return false
        return lowValueSocialRegex.containsMatchIn(combined)
    }

    fun buildSensitiveJson(originalText: String, nowIso: String): JSONObject {
        return JSONObject().apply {
            put("category", "generalNotifications")
            put("priority", "medium")
            put("shortSummary", "Sensitive security or financial alert kept private on device.")
            put("originalText", originalText)
            put("extractedDate", JSONObject.NULL)
            put("extractedTime", JSONObject.NULL)
            put("isDateTimeClear", false)
            put("suggestedAction", "Review privately (not sent to external AI)")
            put("reminderRecommended", false)
            put("voiceAnnouncementRecommended", false)
            put("confidenceScore", 1.0)
            put("processingStatus", "skippedSensitive")
            put("reminderStatus", "none")
            put("analysedAt", nowIso)
        }
    }

    fun buildLowPrioritySocialJson(appName: String, originalText: String, body: String, nowIso: String): JSONObject {
        val summary = if (body.isNotBlank()) body.take(90) else "$appName activity"
        return JSONObject().apply {
            put("category", "socialMedia")
            put("priority", "low")
            put("shortSummary", summary)
            put("originalText", originalText)
            put("extractedDate", JSONObject.NULL)
            put("extractedTime", JSONObject.NULL)
            put("isDateTimeClear", false)
            put("suggestedAction", "Low priority — no action needed")
            put("reminderRecommended", false)
            put("voiceAnnouncementRecommended", false)
            put("confidenceScore", 0.95)
            put("processingStatus", "skippedFiltered")
            put("reminderStatus", "none")
            put("analysedAt", nowIso)
        }
    }

    fun buildFallbackJson(
        source: String,
        title: String,
        body: String,
        originalText: String,
        nowMillis: Long,
        status: String = "fallback",
        errorMessage: String? = null
    ): JSONObject {
        val combined = "$title $body".trim()
        val lower = combined.lowercase(Locale.US)

        var category = "generalNotifications"
        var priority = "medium"
        var reminderRecommended = false
        var voiceRecommended = false

        when {
            Regex("""\b(emergency|asap|urgent|immediately|critical)\b""").containsMatchIn(lower) -> {
                category = "urgentMessages"
                priority = "critical"
                voiceRecommended = true
            }
            Regex("""\b(assignment|submission|homework|project due|deadline|thesis|quiz due)\b""").containsMatchIn(lower) -> {
                category = "assignmentDeadlines"
                priority = "high"
                reminderRecommended = true
                voiceRecommended = true
            }
            Regex("""\b(meeting|standup|sync|zoom|google meet|teams meeting)\b""").containsMatchIn(lower) -> {
                category = "meetings"
                priority = "high"
                reminderRecommended = true
                voiceRecommended = true
            }
            Regex("""\b(appointment|dentist|doctor|clinic|checkup|interview)\b""").containsMatchIn(lower) -> {
                category = "appointments"
                priority = "high"
                reminderRecommended = true
                voiceRecommended = true
            }
            Regex("""\b(university|lecture|semester|professor|exam|campus)\b""").containsMatchIn(lower) -> {
                category = "university"
                priority = "high"
                reminderRecommended = true
            }
            Regex("""\b(bill|payment|invoice|due date|rent|electricity)\b""").containsMatchIn(lower) -> {
                category = "paymentsAndBills"
                priority = "high"
                reminderRecommended = true
            }
            Regex("""\b(flight|boarding|train|gate|hotel|itinerary)\b""").containsMatchIn(lower) -> {
                category = "travel"
                priority = "high"
                reminderRecommended = true
            }
            source == "instagram" || source == "facebook" -> {
                category = "socialMedia"
                priority = "low"
            }
        }

        val (extractedDate, extractedTime) = extractDateAndTime(combined, nowMillis)
        val isClear = extractedDate != null && extractedTime != null
        val action = when {
            reminderRecommended && isClear -> "Open Bee to confirm reminder ($extractedTime)"
            reminderRecommended -> "Open Bee to choose reminder time"
            priority == "critical" -> "Check and respond immediately"
            priority == "low" -> "Low priority — review later"
            else -> "Review notification when convenient"
        }

        val nowIso = formatIsoDateTime(nowMillis)
        return JSONObject().apply {
            put("category", category)
            put("priority", priority)
            put("shortSummary", originalText.replace(Regex("""\s+"""), " ").trim().take(110))
            put("originalText", originalText)
            put("extractedDate", extractedDate ?: JSONObject.NULL)
            put("extractedTime", extractedTime ?: JSONObject.NULL)
            put("isDateTimeClear", isClear)
            put("suggestedAction", action)
            put("reminderRecommended", reminderRecommended)
            put("voiceAnnouncementRecommended", voiceRecommended)
            put("confidenceScore", 0.62)
            put("processingStatus", status)
            put("reminderStatus", "none")
            if (!errorMessage.isNullOrBlank()) {
                put("errorMessage", errorMessage)
            }
            put("analysedAt", nowIso)
        }
    }

    fun parseClaudeResponse(responseBody: String, originalText: String, nowMillis: Long): JSONObject? {
        return try {
            val outer = JSONObject(responseBody)
            val content: JSONArray = outer.optJSONArray("content") ?: return null
            val sb = StringBuilder()
            for (i in 0 until content.length()) {
                val block = content.optJSONObject(i) ?: continue
                if (block.optString("type") == "text") {
                    sb.append(block.optString("text"))
                }
            }
            val raw = sb.toString().trim()
            val start = raw.indexOf('{')
            val end = raw.lastIndexOf('}')
            if (start < 0 || end <= start) return null
            val parsed = JSONObject(raw.substring(start, end + 1))

            val rawDate = parsed.optString("extracted_date", "").trim()
            val validDate = if (Regex("""^\d{4}-\d{2}-\d{2}$""").matches(rawDate)) rawDate else null
            val rawTime = parsed.optString("extracted_time", "").trim()
            val validTime = if (Regex("""^([01]\d|2[0-3]):[0-5]\d$""").matches(rawTime)) rawTime else null
            val isClear = parsed.optBoolean("is_date_time_clear", false) &&
                validDate != null && validTime != null

            JSONObject().apply {
                put("category", parsed.optString("category", "General notifications"))
                put("priority", parsed.optString("priority", "Medium").lowercase(Locale.US))
                put("shortSummary", parsed.optString("short_summary", originalText).ifBlank { originalText })
                put("originalText", parsed.optString("original_text", originalText).ifBlank { originalText })
                put("extractedDate", validDate ?: JSONObject.NULL)
                put("extractedTime", validTime ?: JSONObject.NULL)
                put("isDateTimeClear", isClear)
                put("suggestedAction", parsed.optString("suggested_action", "Review notification"))
                val suggestedTitle = parsed.optString("suggested_reminder_title", "").trim()
                if (suggestedTitle.isNotEmpty() && suggestedTitle.lowercase(Locale.US) != "null") {
                    put("suggestedReminderTitle", suggestedTitle)
                }
                put("reminderRecommended", parsed.optBoolean("reminder_recommended", false))
                put("voiceAnnouncementRecommended", parsed.optBoolean("voice_announcement_recommended", false))
                put("confidenceScore", parsed.optDouble("confidence_score", 0.75).coerceIn(0.0, 1.0))
                put("processingStatus", "completed")
                put("reminderStatus", "none")
                put("analysedAt", formatIsoDateTime(nowMillis))
            }
        } catch (_: Exception) {
            null
        }
    }

    fun extractDateAndTime(text: String, nowMillis: Long): Pair<String?, String?> {
        val lower = text.lowercase(Locale.US)
        val ambiguous = Regex("""\b(sometime|later this week|next week|soon|whenever)\b""")
            .containsMatchIn(lower)

        val cal = Calendar.getInstance().apply { timeInMillis = nowMillis }
        val isoDateFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)

        var isoDate: String? = null
        if (!ambiguous) {
            val isoMatch = Regex("""\b(20\d{2}-\d{2}-\d{2})\b""").find(lower)
            when {
                isoMatch != null -> isoDate = isoMatch.groupValues[1]
                Regex("""\btoday\b|\btonight\b|\bthis evening\b""").containsMatchIn(lower) -> {
                    isoDate = isoDateFormat.format(cal.time)
                }
                Regex("""\btomorrow\b""").containsMatchIn(lower) -> {
                    cal.add(Calendar.DAY_OF_YEAR, 1)
                    isoDate = isoDateFormat.format(cal.time)
                }
                else -> {
                    val weekdays = mapOf(
                        "sunday" to Calendar.SUNDAY,
                        "monday" to Calendar.MONDAY,
                        "tuesday" to Calendar.TUESDAY,
                        "wednesday" to Calendar.WEDNESDAY,
                        "thursday" to Calendar.THURSDAY,
                        "friday" to Calendar.FRIDAY,
                        "saturday" to Calendar.SATURDAY
                    )
                    for ((name, targetDay) in weekdays) {
                        if (Regex("""\b$name\b""").containsMatchIn(lower)) {
                            val currentDay = cal.get(Calendar.DAY_OF_WEEK)
                            var delta = (targetDay - currentDay) % 7
                            if (delta <= 0) delta += 7
                            cal.add(Calendar.DAY_OF_YEAR, delta)
                            isoDate = isoDateFormat.format(cal.time)
                            break
                        }
                    }
                }
            }
        }

        var time24: String? = null
        val amPmMatch = Regex("""\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b""", RegexOption.IGNORE_CASE)
            .find(lower)
        if (amPmMatch != null) {
            var h = amPmMatch.groupValues[1].toIntOrNull() ?: -1
            val m = amPmMatch.groupValues[2].toIntOrNull() ?: 0
            val period = amPmMatch.groupValues[3].lowercase(Locale.US)
            if (h in 1..12 && m in 0..59) {
                if (period == "pm" && h < 12) h += 12
                if (period == "am" && h == 12) h = 0
                time24 = String.format(Locale.US, "%02d:%02d", h, m)
            }
        } else {
            val h24Match = Regex("""\b(?:at\s+)(\d{1,2}):(\d{2})\b""").find(lower)
            if (h24Match != null) {
                val h = h24Match.groupValues[1].toIntOrNull() ?: -1
                val m = h24Match.groupValues[2].toIntOrNull() ?: -1
                if (h in 0..23 && m in 0..59) {
                    time24 = String.format(Locale.US, "%02d:%02d", h, m)
                }
            }
        }

        return Pair(isoDate, time24)
    }

    fun formatIsoDateTime(millis: Long): String {
        val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
        return sdf.format(Date(millis))
    }
}
