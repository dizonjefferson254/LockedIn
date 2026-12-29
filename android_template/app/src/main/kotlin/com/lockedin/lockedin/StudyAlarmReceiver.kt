package com.lockedin.lockedin

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class StudyAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            AlarmScheduler.ACTION_SNOOZE -> {
                val count = intent.getIntExtra(AlarmScheduler.EXTRA_SNOOZE_COUNT, 0)
                AlarmScheduler.scheduleSnooze(context, count)
            }
            AlarmScheduler.ACTION_TEST -> {
                AlarmScheduler.createStudyAlert(context, 0, true)
            }
            AlarmScheduler.ACTION_STUDY -> {
                val count = intent.getIntExtra(AlarmScheduler.EXTRA_SNOOZE_COUNT, 0)
                if (count == 0) AlarmScheduler.scheduleNext(context)
                AlarmScheduler.createStudyAlert(context, count, false)
            }
            AlarmScheduler.ACTION_FOCUS -> {
                val title = intent.getStringExtra(AlarmScheduler.EXTRA_TITLE) ?: "Focus block complete"
                val body = intent.getStringExtra(AlarmScheduler.EXTRA_BODY) ?: "Open LockedIn for your next block."
                AlarmScheduler.createFocusAlert(context, title, body)
            }
        }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        NotificationChannels.ensure(context)
        AlarmScheduler.scheduleNext(context)
        val saved = context.getSharedPreferences(MainActivity.PREFS, Context.MODE_PRIVATE)
            .getString(MainActivity.STATE_KEY, null)
        if (!saved.isNullOrBlank()) {
            try {
                val state = org.json.JSONObject(saved)
                if (state.optBoolean("timerRunning", false)) {
                    val endAt = state.optLong("timerEndsAt", 0L)
                    val remaining = ((endAt - System.currentTimeMillis()) / 1000L).toInt()
                    if (remaining > 0) {
                        val isBreak = state.optString("timerMode", "LEARN") == "BREAK"
                        AlarmScheduler.scheduleFocusNotice(
                            context,
                            remaining,
                            if (isBreak) "Break is over" else "Focus block complete",
                            if (isBreak) "Your break is finished. Byte is ready for the next study block." else "Great focus. Time to take a short break."
                        )
                    }
                }
            } catch (_: Exception) { }
        }
    }
}
