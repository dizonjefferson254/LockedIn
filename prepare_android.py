#!/usr/bin/env python3
"""Generate the standard Flutter Android host project and overlay LockedIn native files."""
from __future__ import annotations

import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TEMPLATE = ROOT / "android_template"
ANDROID = ROOT / "android"


def copy_file(source: Path, destination: Path) -> None:
    if not source.is_file():
        raise FileNotFoundError(f"Required Android template file is missing: {source}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)


def main() -> None:
    if shutil.which("flutter") is None:
        raise SystemExit("Flutter SDK not found on PATH. Install Flutter stable first.")

    with tempfile.TemporaryDirectory(prefix="lockedin_android_scaffold_") as temp:
        scaffold = Path(temp) / "lockedin_scaffold"
        command = [
            "flutter", "create", "--platforms=android",
            "--project-name", "lockedin",
            "--org", "com.lockedin",
            "--android-language", "kotlin",
            str(scaffold),
        ]
        print("Generating Flutter Android host project...", flush=True)
        subprocess.run(command, cwd=ROOT, check=True)
        generated_android = scaffold / "android"
        if not generated_android.is_dir():
            raise FileNotFoundError("flutter create completed without creating android/.")

        if ANDROID.exists():
            shutil.rmtree(ANDROID)
        shutil.copytree(generated_android, ANDROID)

    copy_file(TEMPLATE / "AndroidManifest.xml", ANDROID / "app/src/main/AndroidManifest.xml")

    package = ANDROID / "app/src/main/kotlin/com/lockedin/lockedin"
    for filename in ("MainActivity.kt", "AlarmScheduler.kt", "AlarmRingActivity.kt", "StudyAlarmReceiver.kt"):
        copy_file(TEMPLATE / "app/src/main/kotlin/com/lockedin/lockedin" / filename, package / filename)

    for filename in ("styles.xml", "colors.xml"):
        copy_file(TEMPLATE / "app/src/main/res/values" / filename, ANDROID / "app/src/main/res/values" / filename)

    copy_file(
        TEMPLATE / "app/src/main/res/drawable/ic_launcher_foreground.png",
        ANDROID / "app/src/main/res/drawable/ic_launcher_foreground.png",
    )
    for filename in ("ic_launcher.xml", "ic_launcher_round.xml"):
        copy_file(
            TEMPLATE / "app/src/main/res/mipmap-anydpi-v26" / filename,
            ANDROID / "app/src/main/res/mipmap-anydpi-v26" / filename,
        )

    # The app uses AlarmManager for reminders and requires Android 8.0+.
    gradle_kts = ANDROID / "app/build.gradle.kts"
    gradle_groovy = ANDROID / "app/build.gradle"
    if gradle_kts.exists():
        text = gradle_kts.read_text(encoding="utf-8")
        text = text.replace("minSdk = flutter.minSdkVersion", "minSdk = 26")
        if "kotlin {" in text and 'id("org.jetbrains.kotlin.android")' not in text:
            text = text.replace(
                'id("com.android.application")',
                'id("com.android.application")\n    id("org.jetbrains.kotlin.android")',
                1,
            )
        gradle_kts.write_text(text, encoding="utf-8")
    elif gradle_groovy.exists():
        text = gradle_groovy.read_text(encoding="utf-8")
        text = text.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 26")
        gradle_groovy.write_text(text, encoding="utf-8")
    else:
        raise FileNotFoundError("Generated Android app has no app/build.gradle(.kts).")

    print("Android host generated and LockedIn alarm/resources overlaid.", flush=True)


if __name__ == "__main__":
    main()
