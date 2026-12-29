# LockedIn — physical Android alarm test

This cannot be completed in the source-authoring workspace: there is no Android device/emulator, Android SDK, or compiled APK here. Use this checklist after installing the GitHub Actions APK.

1. Open LockedIn and finish setup. Choose a study time 2–3 minutes ahead for this test, or leave your regular schedule and use **Profile → Test Alarm**.
2. In Android Settings, allow LockedIn notifications. Under **Alarms & reminders**, allow exact alarms if Android asks. On Android 14+, allow full-screen alarm display if the setting is available.
3. Confirm the phone's alarm/media volume is audible, Do Not Disturb is off, and LockedIn's **Study alarm** notification channel is not silent.
4. In LockedIn, open **Profile → Test Alarm**. The app says the test will fire in about 10 seconds.
5. Press Home, swipe LockedIn away from the recent-apps screen (do not use Android Settings → Force stop), lock the phone, and wait at least 15 seconds.
6. Pass criteria: the phone produces an audible alarm/notification while locked, shows the LockedIn alarm UI or a high-priority lock-screen notification according to Android permissions, and **Start Now** opens LockedIn into the Learn focus timer.
7. Schedule the normal reminder for the next 2–3 minutes and repeat with the app swiped away. Verify it fires on the selected day/time.
8. On a normal study reminder, tap **Snooze 5 min**. Verify it rings again after about five minutes. Snooze once more; confirm no third snooze action is offered.
9. Change the reminder time and selected days in **Profile**. Verify the old reminder is replaced and the new schedule takes effect.
10. Reboot the phone and confirm the next scheduled reminder remains configured after you open LockedIn once.

Do not mark the alarm as passed until the physical lock-screen test succeeds. Exact timing and full-screen presentation can be affected by Android version, manufacturer battery policies, notification channel settings, Do Not Disturb, and force-stop behavior.
