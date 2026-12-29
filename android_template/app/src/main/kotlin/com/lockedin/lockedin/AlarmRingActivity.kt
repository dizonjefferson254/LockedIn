package com.lockedin.lockedin

import android.app.Activity
import android.graphics.Color
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class AlarmRingActivity : Activity() {
    private var ringtone: Ringtone? = null
    private var snoozeCount: Int = 0
    private var isTest: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        window.statusBarColor = Color.rgb(8, 13, 24)
        window.navigationBarColor = Color.rgb(8, 13, 24)
        snoozeCount = intent.getIntExtra(AlarmScheduler.EXTRA_SNOOZE_COUNT, 0)
        isTest = intent.getBooleanExtra(AlarmScheduler.EXTRA_IS_TEST, false)
        buildAlarmScreen()
        playAlarmTone()
    }

    private fun buildAlarmScreen() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(28, 30, 28, 30)
            setBackgroundColor(Color.rgb(8, 13, 24))
        }
        val icon = TextView(this).apply {
            text = "◈"
            textSize = 64f
            setTextColor(Color.rgb(92, 242, 197))
            gravity = Gravity.CENTER
        }
        val title = TextView(this).apply {
            text = if (isTest) "TEST ALARM" else "IT'S STUDY TIME"
            textSize = 25f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            setPadding(0, 14, 0, 8)
        }
        val subtitle = TextView(this).apply {
            text = if (isTest) "Your LockedIn alarm can reach your phone." else "Your next cybersecurity mission is waiting. Byte is ready when you are."
            textSize = 15f
            setTextColor(Color.rgb(170, 190, 210))
            gravity = Gravity.CENTER
            setPadding(8, 0, 8, 28)
        }
        val start = Button(this).apply {
            text = "START NOW"
            textSize = 16f
            setTextColor(Color.rgb(8, 13, 24))
            setBackgroundColor(Color.rgb(92, 242, 197))
            setOnClickListener { startNow() }
        }
        root.addView(icon, LinearLayout.LayoutParams(-1, -2))
        root.addView(title, LinearLayout.LayoutParams(-1, -2))
        root.addView(subtitle, LinearLayout.LayoutParams(-1, -2))
        root.addView(start, LinearLayout.LayoutParams(-1, 58).apply { bottomMargin = 12 })
        if (!isTest && snoozeCount < AlarmScheduler.MAX_SNOOZES) {
            val snooze = Button(this).apply {
                text = "SNOOZE 5 MIN  ·  ${AlarmScheduler.MAX_SNOOZES - snoozeCount} LEFT"
                textSize = 13f
                setOnClickListener { snooze() }
            }
            root.addView(snooze, LinearLayout.LayoutParams(-1, 54).apply { bottomMargin = 10 })
        }
        val dismiss = Button(this).apply {
            text = "DISMISS"
            textSize = 12f
            setOnClickListener { dismissAlarm() }
        }
        root.addView(dismiss, LinearLayout.LayoutParams(-1, 48))
        setContentView(root)
    }

    private fun playAlarmTone() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ringtone = RingtoneManager.getRingtone(this, uri)
            ringtone?.audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            if (Build.VERSION.SDK_INT >= 28) ringtone?.isLooping = true
            ringtone?.play()
        } catch (_: Exception) {
            // The high-importance alarm notification remains available if the ringtone API fails.
        }
    }

    private fun stopTone() {
        try { ringtone?.stop() } catch (_: Exception) {}
        ringtone = null
    }

    private fun startNow() {
        stopTone()
        AlarmScheduler.dismissStudyAlert(this)
        val open = android.content.Intent(this, MainActivity::class.java).apply {
            putExtra(MainActivity.EXTRA_START_NOW, true)
            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK or android.content.Intent.FLAG_ACTIVITY_CLEAR_TOP or android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        startActivity(open)
        finish()
    }

    private fun snooze() {
        stopTone()
        AlarmScheduler.dismissStudyAlert(this)
        AlarmScheduler.scheduleSnooze(this, snoozeCount)
        finish()
    }

    private fun dismissAlarm() {
        stopTone()
        AlarmScheduler.dismissStudyAlert(this)
        finish()
    }

    override fun onDestroy() {
        stopTone()
        super.onDestroy()
    }
}
