package com.bee.assistant.bee_assistant

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class NotificationIntelligenceFilterTest {

    @Test
    fun detectsSensitiveOtpAndFinancialNotifications() {
        assertTrue(
            NotificationIntelligenceFilter.isSensitiveContent(
                "Your verification code is 482910. Do not share this OTP."
            )
        )
        assertTrue(
            NotificationIntelligenceFilter.isSensitiveContent(
                "Bank alert: your card ending 4432 debit card PIN was requested."
            )
        )
        assertFalse(
            NotificationIntelligenceFilter.isSensitiveContent(
                "We have a project meeting tomorrow at 10 AM."
            )
        )
        // Normal university/work Gmail alerts with course codes or years must NOT be blocked as OTPs
        assertFalse(
            NotificationIntelligenceFilter.isSensitiveContent(
                "Course code CS 2045 assignment submission deadline is Friday 2026."
            )
        )
        assertFalse(
            NotificationIntelligenceFilter.isSensitiveContent(
                "Please verify your exam registration for Fall 2026."
            )
        )
    }

    @Test
    fun extractsGmailSubjectWithBigTextAndBundledInboxLines() {
        // Single email: subject in EXTRA_TEXT, body preview in EXTRA_BIG_TEXT
        val single = LifeMateNotificationListenerService.extractGmailTitleAndBody(
            preferredTitle = "Prof. Silva",
            text = "Assignment submission deadline is Friday",
            bigText = "Please upload your PDF before 5 PM.",
            textLines = emptyList(),
            subText = "student@gmail.com",
            ticker = null,
            isGroupSummary = false
        )
        assertEquals("Prof. Silva", single.first)
        assertTrue(single.second.contains("Assignment submission deadline is Friday"))
        assertTrue(single.second.contains("Please upload your PDF before 5 PM."))

        // Bundled summary email with InboxStyle lines
        val grouped = LifeMateNotificationListenerService.extractGmailTitleAndBody(
            preferredTitle = "2 new messages",
            text = "student@gmail.com",
            bigText = null,
            textLines = listOf(
                "Library  Book return reminder",
                "University Portal  Your assignment submission deadline is Friday."
            ),
            subText = "student@gmail.com",
            ticker = null,
            isGroupSummary = true
        )
        assertEquals("Gmail", grouped.first)
        assertTrue(grouped.second.contains("assignment submission deadline is Friday"))
    }

    @Test
    fun detectsLowValueSocialNoiseWithoutSuppressingImportantMessages() {
        assertTrue(
            NotificationIntelligenceFilter.isLowValueSocialNoise(
                source = "instagram",
                title = "Instagram",
                body = "Someone liked your photo."
            )
        )
        assertFalse(
            NotificationIntelligenceFilter.isLowValueSocialNoise(
                source = "instagram",
                title = "Alex",
                body = "Urgent project meeting tomorrow at 10 AM"
            )
        )
    }

    @Test
    fun fallbackClassifiesWhatsAppMeetingWithClearDateAndTime() {
        val cal = Calendar.getInstance().apply {
            set(2026, Calendar.DECEMBER, 1, 9, 0, 0)
        }
        val json = NotificationIntelligenceFilter.buildFallbackJson(
            source = "whatsapp",
            title = "Team Group",
            body = "We have a project meeting tomorrow at 10 AM.",
            originalText = "Team Group: We have a project meeting tomorrow at 10 AM.",
            nowMillis = cal.timeInMillis
        )

        assertEquals("meetings", json.getString("category"))
        assertEquals("high", json.getString("priority"))
        assertEquals("2026-12-02", json.getString("extractedDate"))
        assertEquals("10:00", json.getString("extractedTime"))
        assertTrue(json.getBoolean("isDateTimeClear"))
        assertTrue(json.getBoolean("reminderRecommended"))
    }

    @Test
    fun fallbackDoesNotInventTimeForAmbiguousOrDateOnlyMessages() {
        val cal = Calendar.getInstance().apply {
            set(2026, Calendar.DECEMBER, 1, 9, 0, 0)
        }
        val deadlineJson = NotificationIntelligenceFilter.buildFallbackJson(
            source = "gmail",
            title = "University Portal",
            body = "Your assignment submission deadline is Friday.",
            originalText = "University Portal: Your assignment submission deadline is Friday.",
            nowMillis = cal.timeInMillis
        )
        assertEquals("assignmentDeadlines", deadlineJson.getString("category"))
        assertEquals("high", deadlineJson.getString("priority"))
        assertFalse(deadlineJson.isNull("extractedDate"))
        assertTrue(deadlineJson.isNull("extractedTime"))
        assertFalse(deadlineJson.getBoolean("isDateTimeClear"))

        val ambiguousPair = NotificationIntelligenceFilter.extractDateAndTime(
            "Let's catch up sometime next week",
            cal.timeInMillis
        )
        assertNull(ambiguousPair.first)
        assertNull(ambiguousPair.second)
    }

    @Test
    fun parsesValidClaudeJsonResponseSafely() {
        val response = """
            {
              "content": [
                {
                  "type": "text",
                  "text": "{\"category\":\"Meetings\",\"priority\":\"High\",\"short_summary\":\"Project meeting tomorrow at 10 AM\",\"original_text\":\"We have a project meeting tomorrow at 10 AM.\",\"extracted_date\":\"2026-12-02\",\"extracted_time\":\"10:00\",\"is_date_time_clear\":true,\"suggested_action\":\"Remind 30 minutes before\",\"suggested_reminder_title\":\"Project Meeting\",\"reminder_recommended\":true,\"voice_announcement_recommended\":true,\"confidence_score\":0.96}"
                }
              ]
            }
        """.trimIndent()

        val parsed = NotificationIntelligenceFilter.parseClaudeResponse(
            responseBody = response,
            originalText = "We have a project meeting tomorrow at 10 AM.",
            nowMillis = System.currentTimeMillis()
        )
        assertNotNull(parsed)
        assertEquals("Meetings", parsed!!.getString("category"))
        assertEquals("high", parsed.getString("priority"))
        assertEquals("2026-12-02", parsed.getString("extractedDate"))
        assertEquals("10:00", parsed.getString("extractedTime"))
        assertTrue(parsed.getBoolean("isDateTimeClear"))
        assertEquals("completed", parsed.getString("processingStatus"))
    }
}
