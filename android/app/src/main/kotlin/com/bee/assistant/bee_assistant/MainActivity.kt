package com.bee.assistant.bee_assistant

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var methodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureTalkToBeeIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        NotificationBridge.setAppForeground(true)
    }

    override fun onPause() {
        NotificationBridge.setAppForeground(false)
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val notificationId = captureTalkToBeeIntent(intent)
        if (!notificationId.isNullOrBlank()) {
            methodChannel?.invokeMethod(
                "onTalkToBeeNotificationTapped",
                mapOf("notificationId" to notificationId)
            )
        }
    }

    private fun captureTalkToBeeIntent(intent: Intent?): String? {
        if (intent == null) return null
        val isTalkAction = intent.getBooleanExtra(NotificationBridge.EXTRA_ACTION_TALK_TO_BEE, false)
        val notifId = intent.getStringExtra(NotificationBridge.EXTRA_SOURCE_NOTIFICATION_ID)
        if (isTalkAction && !notifId.isNullOrBlank()) {
            NotificationBridge.setPendingTalkToBeeNotification(notifId)
            return notifId
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NotificationBridge.METHOD_CHANNEL
        )
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isPermissionGranted" -> {
                    result.success(
                        NotificationBridge.isNotificationAccessGranted(applicationContext)
                    )
                }

                "isServiceConnected" -> {
                    result.success(NotificationBridge.isServiceConnected())
                }

                "openNotificationAccessSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }

                "getPendingNotifications" -> {
                    result.success(
                        NotificationBridge.drainPendingNotifications(applicationContext)
                    )
                }

                "getActiveNotifications" -> {
                    result.success(NotificationBridge.getActiveNotifications())
                }

                "syncBackgroundConfig" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                    BackgroundAiConfig.save(applicationContext, args)
                    result.success(true)
                }

                "getDeviceAudioAndLockState" -> {
                    result.success(
                        NotificationBridge.getDeviceAudioAndLockState(applicationContext)
                    )
                }

                "consumePendingTalkToBeeNotification" -> {
                    result.success(NotificationBridge.consumePendingTalkToBeeNotification())
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NotificationBridge.EVENT_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                NotificationBridge.attachEventSink(events)
            }

            override fun onCancel(arguments: Any?) {
                NotificationBridge.attachEventSink(null)
            }
        })
    }

    override fun onDestroy() {
        NotificationBridge.setAppForeground(false)
        NotificationBridge.attachEventSink(null)
        methodChannel = null
        super.onDestroy()
    }
}
