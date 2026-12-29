package com.lockedin.lockedin

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var lockedChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NotificationChannels.ensure(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        lockedChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        lockedChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "loadState" -> {
                    val value = getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(STATE_KEY, "{}")
                    result.success(value)
                }
                "saveState" -> {
                    val value = call.argument<String>("state") ?: "{}"
                    getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(STATE_KEY, value).apply()
                    result.success(true)
                }
                "configureAlarm" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                    AlarmScheduler.saveAndSchedule(this, args)
                    result.success(true)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
                    }
                    result.success(true)
                }
                "requestExactAlarmPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val manager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                        if (!manager.canScheduleExactAlarms()) {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        }
                    }
                    result.success(true)
                }
                "requestFullScreenPermission" -> {
                    if (Build.VERSION.SDK_INT >= 34) {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        if (!manager.canUseFullScreenIntent()) {
                            startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")))
                        }
                    }
                    result.success(true)
                }
                "alarmStatus" -> result.success(alarmStatus())
                "testAlarm" -> {
                    AlarmScheduler.scheduleTest(this)
                    result.success(true)
                }
                "scheduleFocusNotification" -> {
                    val seconds = (call.argument<Number>("seconds")?.toInt() ?: 60).coerceAtLeast(1)
                    val title = call.argument<String>("title") ?: "Focus block complete"
                    val body = call.argument<String>("body") ?: "Open LockedIn for your next block."
                    AlarmScheduler.scheduleFocusNotice(this, seconds, title, body)
                    result.success(true)
                }
                "cancelFocusNotification" -> {
                    AlarmScheduler.cancelFocusNotice(this)
                    result.success(true)
                }
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank() || !(url.startsWith("https://") || url.startsWith("http://"))) {
                        result.error("INVALID_URL", "Only http/https links can be opened", null)
                    } else {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_FAILED", e.message, null)
                        }
                    }
                }
                "consumeLaunchAction" -> {
                    val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    val shouldStart = intent?.getBooleanExtra(EXTRA_START_NOW, false) == true ||
                        prefs.getBoolean(PENDING_START_KEY, false)
                    intent?.removeExtra(EXTRA_START_NOW)
                    prefs.edit().remove(PENDING_START_KEY).apply()
                    if (shouldStart) AlarmScheduler.dismissStudyAlert(this)
                    result.success(shouldStart)
                }
                "acknowledgeLaunchAction" -> {
                    getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(PENDING_START_KEY).apply()
                    intent?.removeExtra(EXTRA_START_NOW)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(EXTRA_START_NOW, false)) {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(PENDING_START_KEY, true).apply()
            lockedChannel?.invokeMethod("startNow", null)
            intent.removeExtra(EXTRA_START_NOW)
        }
    }


    private fun alarmStatus(): Map<String, Boolean> {
        val exact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
        } else true
        val notifications = if (Build.VERSION.SDK_INT >= 33) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        } else true
        val fullScreen = if (Build.VERSION.SDK_INT >= 34) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).canUseFullScreenIntent()
        } else true
        return mapOf("exact" to exact, "notifications" to notifications, "fullScreen" to fullScreen)
    }

    companion object {
        const val CHANNEL = "com.lockedin/native"
        const val PREFS = "lockedin_android"
        const val STATE_KEY = "app_state"
        const val EXTRA_START_NOW = "lockedin_start_now"
        const val PENDING_START_KEY = "pending_start_now"
        const val REQUEST_NOTIFICATIONS = 8101
    }
}
