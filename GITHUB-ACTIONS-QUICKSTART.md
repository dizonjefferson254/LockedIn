# Build LockedIn for free with GitHub Actions

The source bundle includes `.github/workflows/android-apk.yml`. This workflow installs Flutter and Android build tools on a GitHub-hosted runner, validates the curriculum, runs `flutter analyze`, runs the Flutter tests, builds a debug APK and uploads it as an artifact.

## 1. Create a repository

Create a new repository on GitHub. Choose **Public** if you want to use standard GitHub-hosted Actions runners without consuming private-repository minutes. Public means the app source becomes visible to everyone. Do not upload passwords, API keys, personal records or private keys. This project contains no required secrets.

GitHub Free private repositories have included Actions usage limits; usage beyond the allowance may be billed. Check GitHub's current Actions billing page before using a private repository.

## 2. Push the source from Windows

Extract `LockedIn-android-source.zip`. Open PowerShell in the extracted `LockedIn` folder (the folder containing `pubspec.yaml` and `.github`). Install Git for Windows if needed, then run:

```powershell
git init
git add .
git commit -m "Add LockedIn Android app"
git branch -M main
git remote add origin https://github.com/YOUR-USERNAME/LockedIn.git
git push -u origin main
```

Replace the remote URL with the repository URL GitHub gives you. If Git says your name/email is not configured, set those in Git before repeating the commit.

## 3. Wait for the workflow result

Open your repository on GitHub and select **Actions**. The push to `main` should start **Build LockedIn Android APK** automatically. You can also select the workflow and choose **Run workflow**.

A successful run is marked green. Open it and find the **Artifacts** section at the bottom. Download **LockedIn-debug-APK** and unzip it to get `LockedIn-debug.apk`.

If a run fails, open the failed step and copy the complete error log. Do not assume an APK was created unless the workflow run is green and the artifact is present.

## 4. Install and test

Transfer `LockedIn-debug.apk` to an Android 8.0+ phone and install it. Complete onboarding, allow the requested notifications/exact-alarm/full-screen permissions where Android offers them, then follow `DEVICE-ALARM-TEST.md`.

The artifact is a debug APK for personal testing, not a Play Store release. GitHub retains it for 14 days, so download it before it expires.
