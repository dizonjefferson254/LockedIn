# LockedIn — Android cybersecurity study coach

LockedIn is a local-first Flutter Android app for students who are new to cybersecurity and need a structured, free learning plan. The Flutter UI is paired with native Kotlin Android alarm scheduling.

## What is included

- First-run setup for daily study time, study days, reminder time and starting skill level.
- A six-stage, 180-mission curriculum. Each mission includes a practical task, estimated minutes, a resource link and its own multiple-choice knowledge check.
- Weekly review missions on days 7, 14, 21 and 28 of each month, plus a month-end challenge on day 30.
- Progress, XP, completion dates and focus-timer settings saved locally using Android SharedPreferences.
- A level map with locked stages; a missed day does not erase progress or skip the next unfinished mission.
- Career guide for SOC analyst, penetration tester, digital forensics and incident response, security governance and compliance, cloud security and application security.
- Focus timer with adjustable Learn and Break blocks, defaulting to 25 and 5 minutes. A native Android notification is scheduled for the end of a running block so it can remind you while the app is in the background.
- A local scripted study buddy (Byte). No account, server, paid AI API, subscription or advertising SDK is used.
- Native Android weekly alarm with a full-screen ringing activity when Android permits it, Start Now, two 5-minute snoozes, and a Test Alarm button.
- Neon dark interface, custom in-app mascot, adaptive launcher icon, XP, streaks, badges and celebration animation.

## Free learning resources

The curriculum links to official or public learning material. Some platforms also list paid courses or optional extras, so the app labels the free part and tells learners to skip paid checkout items. Important examples:

- Cisco Introduction to Cybersecurity and Networking Basics are listed as free, self-paced beginner courses.
- TryHackMe's free-rooms page is used rather than paid rooms or paid learning paths. Its age and content rules still apply; under-18 users may face content/community limits. Follow the platform's own restrictions and only practise in rooms assigned by the platform.
- PortSwigger Web Security Academy describes its training and labs as 100% free.
- OverTheWire Bandit is used only as its own training game.
- The old picoCTF portal has moved to Carnegie Mellon CyLab Security Academy; the curriculum uses the current get-started page.
- Linux Journey now redirects to its maintained LabEx home. The Linux Journey learning content is free; optional paid LabEx features are not required.
- One platform from the initial wish list is intentionally not linked because its current terms require parent/guardian acceptance for under-18 use.

Learning and practice must remain inside the named platform's training environment, a teacher-assigned lab, a system you own, or a system for which you have explicit written permission. Do not test random public websites or networks.

## Requirements

- Windows 10/11
- Flutter SDK (stable channel) installed and added to PATH
- Android Studio with Android SDK and command-line tools
- Java/JDK compatible with the Android Gradle Plugin installed by your Flutter SDK (Android Studio's bundled JBR is usually suitable)
- Android 8.0 (API 26) or newer phone or emulator
- Internet access for the first Flutter/Gradle dependency download and to open external learning resources

This project deliberately has no third-party Flutter packages; `pubspec.yaml` only depends on Flutter itself and `flutter_test` for tests. A curriculum validator (`python validate_curriculum.py`) and Flutter asset tests (`flutter test`) are included.

## Build the APK on Windows

1. Install Flutter using the official instructions: <https://docs.flutter.dev/get-started/install/windows/mobile>.
2. Add the Flutter `bin` directory to the Windows `PATH`. Close and reopen PowerShell after changing PATH.
3. Install Android Studio. In its SDK Manager, install an Android SDK platform, Android SDK Build-Tools, Android SDK Platform-Tools and Android SDK Command-line Tools (latest).
4. Open PowerShell and run:

   ```powershell
   flutter doctor -v
   flutter doctor --android-licenses
   ```

   Accept the Android SDK licences. Resolve any missing Flutter or Android toolchain item reported by `flutter doctor`.
5. Extract this ZIP to a short folder path such as `C:\Projects\LockedIn`.
6. Open PowerShell in that extracted `LockedIn` folder and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build-apk.ps1
   ```

   Or double-click `BUILD-LOCKEDIN.bat`.
7. The first build script run creates the standard Flutter `android/` platform folder and overlays the native alarm code, manifest, app theme and launcher icon. It then runs `flutter pub get` and builds a debug APK.
8. The output is copied to:

   ```text
   LockedIn-debug.apk
   ```

9. Copy `LockedIn-debug.apk` to your Android phone (USB, cloud drive or local file transfer), open it and follow Android's install prompt. Android may ask you to allow your file manager/browser to install that APK. You can revoke that permission after installing.

You can also install it with ADB from PowerShell after enabling USB debugging and connecting your own phone:

```powershell
adb install -r .\LockedIn-debug.apk
```

To open the app in Android Studio, install the Flutter plugin (it will offer the Dart plugin) and open the **LockedIn project root** (the folder containing `pubspec.yaml`), not its `android` subfolder. The provided PowerShell build script is the simplest first build path.

## Alarm setup and Android limits

- On first setup, allow notifications. Then return to Profile → Review Permissions and tap again to grant exact-alarm access and, on Android 14+, full-screen alarm display access. Android presents these one at a time.
- Tap **Test Alarm** and lock the phone to verify the device's actual behavior before relying on the schedule.
- The weekly reminder is scheduled by Android's `AlarmManager`, so it is not dependent on a Dart timer or the Flutter screen being alive. It is re-scheduled after reboot, time changes and app update.
- Android 12+ uses the exact-alarm special access setting. If exact-alarm access is denied, the app falls back to an inexact idle-allowed alarm, which can be delayed.
- Android 14+ can restrict full-screen alarm display. If full-screen permission is unavailable or denied, Android may show a high-priority alarm notification instead of opening the ringing screen.
- Do Not Disturb, silent mode, notification-channel settings, battery controls and manufacturer-specific background restrictions can affect audible behavior. The app cannot override the user's device settings.
- Swiping the app away is not the same as force-stopping it. Force-stopping an app can prevent Android alarms until the app is opened again.
- Snooze is limited to two 5-minute repeats. Start Now switches to the Learn timer.

## Data and privacy

The app stores the setup, lesson progress, XP and focus timer state in local Android SharedPreferences. It does not upload study history. External resource pages open in the user's browser. Android cloud backup is disabled for this app. Uninstalling it removes its local progress.

## Testing checklist

The source package includes a Python validator and Flutter asset tests for curriculum structure, quiz shape and resource references. This workspace did not have Flutter, the Android SDK or a physical Android device installed, so an APK could not be compiled or installed here. The native alarm behavior (including lock-screen/full-screen handling), notification permissions and small-screen layout therefore still require a build and test on a real Android phone. Do not treat the alarm as verified until Test Alarm works on the target phone.

## Build APK for free with GitHub Actions (no local Flutter install)

The repository now includes `.github/workflows/android-apk.yml`. It creates the Android host project, installs the native alarm code, validates the curriculum, runs `flutter analyze` and the Flutter tests, builds a debug APK and uploads it as a workflow artifact. No API keys, signing secrets or paid AI service are needed.

1. Create a new **public** repository on GitHub if you are comfortable publishing this generic app source. Standard GitHub-hosted Actions runners are free for public repositories. If you choose a private repository instead, GitHub Free includes a limited amount of compute and storage; usage beyond the allowance may be billed, so check the current billing page first.
2. Extract this ZIP on Windows. Open PowerShell in the extracted `LockedIn` project root (the folder containing `pubspec.yaml` and `.github`).
3. Make sure Git for Windows is installed, then run the following commands. Replace the URL with the repository URL shown by GitHub:

   ```powershell
   git init
   git add .
   git commit -m "Add LockedIn Android app"
   git branch -M main
   git remote add origin https://github.com/YOUR-USERNAME/LockedIn.git
   git push -u origin main
   ```

4. On GitHub, open the repository's **Actions** tab. Select **Build LockedIn Android APK**. The workflow also starts automatically after the push; choose **Run workflow** if you want to trigger it manually.
5. Open the completed green workflow run. At the bottom, download the **LockedIn-debug-APK** artifact and extract it. It contains `LockedIn-debug.apk`.
6. Transfer the APK to your Android phone, install it, and follow `DEVICE-ALARM-TEST.md` before relying on reminders.

The GitHub Actions artifact is retained for 14 days. Download it before it expires. The resulting APK is a debug build for personal installation/testing, not a Play Store release build. A public repository makes the app source public; do not put passwords, personal information or private keys in it.

## Daily time changes the plan

The `minutesPerDay` setting in onboarding and Profile is fed into `StudyPlan.forDailyMinutes()`, which recalculates the Today screen's Learn / Break / Practice / Recap blocks immediately. The same mission remains queued when its estimated task time exceeds the learner's selected daily budget, so the learner can complete it over multiple sessions without losing progress.

The unit test `test/study_plan_test.dart` asserts that (the test is included but has not been executed in this SDK-less workspace):

- 30 minutes becomes 16 Learn + 3 Break + 8 Practice + 3 Recap.
- 60 minutes becomes 33 Learn + 6 Break + 15 Practice + 6 Recap.
- Each allocation sums exactly to the selected daily total.

## Screenshots and device test status

This source workspace has no Flutter SDK, Android SDK, emulator or attached Android phone. I have not fabricated screenshots or labelled design images as runtime screenshots. Actual screenshots for the onboarding, Today, Map, Focus, Careers, Profile and alarm screens must be captured after the CI APK is installed and launched on a device/emulator. The physical alarm checklist is in `DEVICE-ALARM-TEST.md`.
