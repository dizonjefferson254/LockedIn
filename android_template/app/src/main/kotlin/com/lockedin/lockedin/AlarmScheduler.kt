package com.lockedin.lockedin

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.graphics.drawable.Icon
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

object NotificationChannels {
    const val STUDY = "lockedin_study_alarm_v1"
    const val FOCUS = "lockedin_focus_notice_v1"

    fun ensure(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(STUDY) == null) {
            val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val audio = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val channel = NotificationChannel(STUDY, "Study alarm", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Your scheduled LockedIn study alarm"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 250, 500, 250, 700)
                setSound(sound, audio)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
        }
        if (manager.getNotificationChannel(FOCUS) == null) {
            val channel = NotificationChannel(FOCUS, "Focus block reminders", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Notifies you when a learn or break block ends"
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
        }
    }
}

object AlarmScheduler {
    private const val CONFIG = "study_alarm_config"
    private const val REQUEST_STUDY = 1001
    private const val REQUEST_TEST = 1002
    private const val REQUEST_FOCUS = 1003
    private const val REQUEST_RING = 2001
    private const val REQUEST_START = 2002
    private const val REQUEST_SNOOZE = 2003
    private const val REQUEST_ALARM_CLOCK_SHOW = 2004
    private const val REQUEST_FOCUS_OPEN = 2005
    private const val NOTIFICATION_STUDY = 4101
    private const val NOTIFICATION_FOCUS = 4102
    const val MAX_SNOOZES = 2
    const val SNOOZE_MINUTES = 5

    const val ACTION_STUDY = "com.lockedin.lockedin.STUDY_ALARM"
    const val ACTION_TEST = "com.lockedin.lockedin.TEST_ALARM"
    const val ACTION_SNOOZE = "com.lockedin.lockedin.SNOOZE_ALARM"
    const val ACTION_FOCUS = "com.lockedin.lockedin.FOCUS_NOTICE"
    const val EXTRA_SNOOZE_COUNT = "snooze_count"
    const val EXTRA_IS_TEST = "is_test"
    const val EXTRA_TITLE = "notice_title"
    const val EXTRA_BODY = "notice_body"

    fun saveAndSchedule(context: Context, args: Map<String, Any?>) {
        val json = JSONObject()
        json.put("enabled", args["enabled"] as? Boolean ?: false)
        json.put("hour", (args["hour"] as? Number)?.toInt() ?: 18)
        json.put("minute", (args["minute"] as? Number)?.toInt() ?: 30)
        val days = args["days"] as? List<*> ?: emptyList<Any>()
        val dayArray = org.json.JSONArray()
        days.filterIsInstance<Number>().forEach { dayArray.put(it.toInt()) }
        json.put("days", dayArray)
        context.getSharedPreferences(MainActivity.PREFS, Context.MODE_PRIVATE)
            .edit().putString(CONFIG, json.toString()).apply()
        scheduleNext(context)
    }

    fun scheduleNext(context: Context) {
        val prefs = context.getSharedPreferences(MainActivity.PREFS, Context.MODE_PRIVATE)
        cancelStudy(context)
        cancelSnooze(context)
        val raw = prefs.getString(CONFIG, null) ?: return
        val config = try { JSONObject(raw) } catch (_: Exception) { return }
        if (!config.optBoolean("enabled", false)) return
        val daysJson = config.optJSONArray("days") ?: return
        val days = mutableSetOf<Int>()
        for (i in 0 until daysJson.length()) days.add(daysJson.optInt(i))
        if (days.isEmpty()) return
        val hour = config.optInt("hour", 18).coerceIn(0, 23)
        val minute = config.optInt("minute", 30).coerceIn(0, 59)
        val now = System.currentTimeMillis()
        var trigger = 0L
        for (offset in 0..7) {
            val candidate = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, offset)
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val androidDay = candidate.get(Calendar.DAY_OF_WEEK)
            val dartWeekday = ((androidDay + 5) % 7) + 1 // Monday=1 .. Sunday=7
            if (days.contains(dartWeekday) && candidate.timeInMillis > now + 3_000L) {
                trigger = candidate.timeInMillis
                break
            }
        }
        if (trigger == 0L) return
        scheduleStudyAt(context, trigger, 0)
    }

    fun cancelStudy(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_STUDY)
        val pending = PendingIntent.getBroadcast(context, REQUEST_STUDY, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        manager.cancel(pending)
        pending.cancel()
    }

    private fun cancelSnooze(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_STUDY)
        val pending = PendingIntent.getBroadcast(context, REQUEST_SNOOZE, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        manager.cancel(pending)
        pending.cancel()
    }

    private fun scheduleStudyAt(context: Context, whenMillis: Long, snoozeCount: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_STUDY)
            .putExtra(EXTRA_SNOOZE_COUNT, snoozeCount)
        val pending = PendingIntent.getBroadcast(context, REQUEST_STUDY, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val exact = canExact(manager)
        if (exact) {
            val show = PendingIntent.getActivity(
                context, REQUEST_ALARM_CLOCK_SHOW,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(whenMillis, show), pending)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMillis, pending)
        }
    }

    fun scheduleTest(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_TEST)
            .putExtra(EXTRA_IS_TEST, true).putExtra(EXTRA_SNOOZE_COUNT, 0)
        val pending = PendingIntent.getBroadcast(context, REQUEST_TEST, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val target = System.currentTimeMillis() + 10_000L
        if (canExact(manager)) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
        else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
    }

    fun scheduleSnooze(context: Context, previousCount: Int) {
        val nextCount = previousCount + 1
        if (nextCount > MAX_SNOOZES) return
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_STUDY)
            .putExtra(EXTRA_SNOOZE_COUNT, nextCount)
        val pending = PendingIntent.getBroadcast(context, REQUEST_SNOOZE, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val target = System.currentTimeMillis() + SNOOZE_MINUTES * 60_000L
        if (canExact(manager)) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
        else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
    }

    fun scheduleFocusNotice(context: Context, seconds: Int, title: String, body: String) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_FOCUS)
            .putExtra(EXTRA_TITLE, title).putExtra(EXTRA_BODY, body)
        val pending = PendingIntent.getBroadcast(context, REQUEST_FOCUS, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val target = System.currentTimeMillis() + seconds.coerceAtLeast(1) * 1000L
        if (canExact(manager)) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
        else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
    }

    fun cancelFocusNotice(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_FOCUS)
        val pending = PendingIntent.getBroadcast(context, REQUEST_FOCUS, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        manager.cancel(pending)
        pending.cancel()
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTIFICATION_FOCUS)
    }

    internal fun createStudyAlert(context: Context, snoozeCount: Int, isTest: Boolean) {
        NotificationChannels.ensure(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val ringIntent = Intent(context, AlarmRingActivity::class.java)
            .putExtra(EXTRA_SNOOZE_COUNT, snoozeCount)
            .putExtra(EXTRA_IS_TEST, isTest)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val fullScreen = PendingIntent.getActivity(context, REQUEST_RING, ringIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val startIntent = Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_START_NOW, true)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val start = PendingIntent.getActivity(context, REQUEST_START, startIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val snoozeIntent = Intent(context, StudyAlarmReceiver::class.java).setAction(ACTION_SNOOZE)
            .putExtra(EXTRA_SNOOZE_COUNT, snoozeCount)
        val snooze = PendingIntent.getBroadcast(context, REQUEST_SNOOZE, snoozeIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = Notification.Builder(context, NotificationChannels.STUDY)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(if (isTest) "LockedIn test alarm" else "It's study time — lock in!")
            .setContentText(if (isTest) "Your test alarm is working." else "Byte is ready. Start your next cybersecurity mission.")
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(false)
            .setOngoing(true)
            .setFullScreenIntent(fullScreen, true)
            .setContentIntent(start)
            .addAction(Notification.Action.Builder(Icon.createWithResource(context, android.R.drawable.ic_media_play), "START NOW", start).build())
            .apply { if (!isTest && snoozeCount < MAX_SNOOZES) addAction(Notification.Action.Builder(Icon.createWithResource(context, android.R.drawable.ic_lock_idle_alarm), "SNOOZE 5 MIN", snooze).build()) }
            .build()
        manager.notify(NOTIFICATION_STUDY, notification)
    }

    internal fun createFocusAlert(context: Context, title: String, body: String) {
        NotificationChannels.ensure(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val open = PendingIntent.getActivity(
            context, REQUEST_FOCUS_OPEN,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = Notification.Builder(context, NotificationChannels.FOCUS)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        manager.notify(NOTIFICATION_FOCUS, notification)
    }

    internal fun dismissStudyAlert(context: Context) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTIFICATION_STUDY)
    }

    private fun canExact(manager: AlarmManager): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
}
