# LockedIn — verification report

Audit date: 2026-12-29

## Passed in this workspace

- [x] `python validate_curriculum.py` passes.
- [x] Exactly 180 daily missions exist, indexed Day 1 through Day 180.
- [x] Six stages contain 30 missions each.
- [x] Weekly review missions exist on days 7, 14, 21 and 28 of every month (24 total).
- [x] Monthly challenge exists on day 30 of each month (6 total).
- [x] Every mission has a task, estimate, resource, four distinct choices, answer key and explanation.
- [x] All 180 task descriptions and all 180 quiz prompts are unique.
- [x] All 18 lesson resource keys map to the matching curated URL and free-access note.
- [x] All resource destinations use HTTPS.
- [x] All Android XML template files parse successfully.
- [x] Flutter source delimiter/static structure check passes.
- [x] GitHub Actions workflow YAML parses.
- [x] CI workflow includes `flutter analyze`, `flutter test`, curriculum validation and debug APK build.
- [x] `prepare_android.py` passes Python bytecode compilation.
- [x] Study-plan allocation arithmetic was independently checked for 15, 30, 45, 60 and 90 minutes; all blocks sum to the chosen budget.
- [x] UI wiring reviewed: Profile time chips update `minutesPerDay`, which feeds the Today screen plan card.
- [x] A cross-platform Android host preparation script and GitHub Actions workflow are included.
- [x] Study-plan unit tests were added for 15/30/45/60/90-minute totals and for a 30-minute versus 60-minute plan.
- [x] Alarm rescheduling was corrected so returning to the foreground or reopening the app does not cancel a pending snooze. Alarm config is refreshed on setup/profile schedule edits or when alarm permission state changes; changing only the study-minute budget does not reset the alarm.
- [x] Test alarms no longer advertise a snooze action.

## Verified resource access

See `RESOURCE-AUDIT.md` for the full 18-item URL list and scope/caveats. Official results/pages confirmed the free status of the Cisco courses, the TryHackMe free-room directory, PortSwigger Academy, CyLab Security Academy, Microsoft Learn training, Wireshark and Linux Journey. Public references such as Ubuntu, Cloudflare, MDN, NIST, MITRE, CISA, OWASP, Git Pro and OverTheWire are free to read/use as described there. Some external platforms also have paid add-ons; no paid add-on is required by LockedIn's tasks.

## Not completed or not verifiable here

- [ ] Flutter/Dart unit tests (`flutter test`) have not been executed because Flutter and Dart are not installed in this workspace. The Dart tests are included in the GitHub Actions build workflow.
- [ ] `flutter analyze` has not been executed locally for the same reason; it is included in the GitHub Actions workflow.
- [ ] Android Gradle/Kotlin build and APK compilation have not been run because the Android SDK is absent and this environment cannot resolve external download hosts to install Flutter/Android SDK.
- [ ] GitHub Actions workflow has not been run: it is included in the ZIP, but must be pushed to a GitHub repository to execute.
- [ ] No installable APK is attached because no build completed.
- [ ] No runtime screenshots have been captured for Onboarding, Today, Map, Focus, Careers, Profile or Alarm. The workspace has no emulator/device; no mockup is being passed off as a screenshot.
- [ ] Alarm ringing with app swiped away and phone locked has not been physically tested. Follow `DEVICE-ALARM-TEST.md` after installing the APK.
- [ ] Persistence across actual app restarts, every control tap, small-phone layout, Android notification permissions, exact-alarm access, full-screen intent access, reboot recovery and manufacturer-specific behavior require Android runtime testing.

## Why runtime testing is unavailable

This workspace has Java 21 and `kotlinc`, but no `flutter`, `dart`, `adb`, `sdkmanager`, Android SDK `android.jar` or emulator command. Attempts to resolve/download Flutter and GitHub from this runtime failed at DNS resolution. The GitHub Actions workflow is the free cloud-build route provided so Flutter and Android SDK can be installed on a GitHub-hosted runner instead.

## Status summary

**Source checks and a CI build path are prepared; no APK, Flutter analyzer/test result, runtime screenshots or physical alarm verification are available yet.** Do not treat the alarm as verified until the lock-screen test passes on the target phone.
