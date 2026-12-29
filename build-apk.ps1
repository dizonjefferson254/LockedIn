param(
    [switch]$SkipPrepare
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $projectRoot
try {
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
        throw 'Flutter SDK not found. Install Flutter and add flutter\bin to PATH, then reopen PowerShell.'
    }
    if (-not $SkipPrepare) {
        & (Join-Path $projectRoot 'prepare_android.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'Android platform preparation failed.' }
    }

    # Finalization: ensure generated Kotlin DSL has its plugin when using the legacy Kotlin block.
    $gradleKtsPath = Join-Path $projectRoot 'android\app\build.gradle.kts'
    if (Test-Path $gradleKtsPath) {
        $gradleText = [System.IO.File]::ReadAllText($gradleKtsPath)
        if (($gradleText -match '(?m)^\s*kotlin\s*\{') -and ($gradleText -notmatch 'id\("org\.jetbrains\.kotlin\.android"\)')) {
            $gradleText = [regex]::Replace($gradleText, 'id\("com\.android\.application"\)', 'id("com.android.application")' + [Environment]::NewLine + '    id("org.jetbrains.kotlin.android")', 1)
            [System.IO.File]::WriteAllText($gradleKtsPath, $gradleText, [System.Text.UTF8Encoding]::new($false))
            Write-Host 'Applied Kotlin Android plugin to generated app Gradle file.' -ForegroundColor Green
        }
    }
    $gradleGroovyPath = Join-Path $projectRoot 'android\app\build.gradle'
    if (Test-Path $gradleGroovyPath) {
        $gradleText = [System.IO.File]::ReadAllText($gradleGroovyPath)
        if (($gradleText -match '(?m)^\s*kotlin\s*\{') -and ($gradleText -notmatch 'org\.jetbrains\.kotlin\.android')) {
            $marker = "id 'com.android.application'"
            $gradleText = $gradleText.Replace($marker, $marker + [Environment]::NewLine + "    id 'org.jetbrains.kotlin.android'")
            [System.IO.File]::WriteAllText($gradleGroovyPath, $gradleText, [System.Text.UTF8Encoding]::new($false))
            Write-Host 'Applied Kotlin Android plugin to generated app Gradle file.' -ForegroundColor Green
        }
    }
    Write-Host 'Checking Flutter and Android toolchain...' -ForegroundColor Cyan
    flutter doctor -v
    if ($LASTEXITCODE -ne 0) { Write-Warning 'flutter doctor reported issues. Continuing to dependency resolution.' }

    Write-Host 'Validating the 180-day curriculum...' -ForegroundColor Cyan
    if (Get-Command python -ErrorAction SilentlyContinue) {
        python (Join-Path $projectRoot 'validate_curriculum.py')
        if ($LASTEXITCODE -ne 0) { throw 'Curriculum validation failed.' }
    } elseif (Get-Command py -ErrorAction SilentlyContinue) {
        py -3 (Join-Path $projectRoot 'validate_curriculum.py')
        if ($LASTEXITCODE -ne 0) { throw 'Curriculum validation failed.' }
    } else {
        throw 'Python 3 is required to validate the curriculum. Install Python 3 and retry.'
    }

    Write-Host 'Fetching Flutter packages...' -ForegroundColor Cyan
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed. Check internet access and the Flutter/Dart installation.' }

    Write-Host 'Running Flutter tests...' -ForegroundColor Cyan
    flutter test --reporter expanded
    if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed. Fix the reported test errors before building.' }

    Write-Host 'Building the debug APK...' -ForegroundColor Cyan
    flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'APK build failed. Copy the full error output when asking for help.' }

    $builtApk = Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-debug.apk'
    if (-not (Test-Path $builtApk)) { throw "Flutter reported success but the APK was not found at $builtApk" }
    $finalApk = Join-Path $projectRoot 'LockedIn-debug.apk'
    Copy-Item $builtApk $finalApk -Force
    Write-Host ''
    Write-Host 'BUILD SUCCESSFUL' -ForegroundColor Green
    Write-Host "APK: $finalApk" -ForegroundColor Green
    Write-Host 'Copy LockedIn-debug.apk to your Android phone and open it to install.' -ForegroundColor Green
}
finally {
    Pop-Location
}
