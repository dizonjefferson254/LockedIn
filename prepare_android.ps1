$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$androidDir = Join-Path $projectRoot 'android'
$nativeActivity = Join-Path $androidDir 'app\src\main\kotlin\com\lockedin\lockedin\MainActivity.kt'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter was not found in PATH. Install the Flutter SDK, add its bin folder to PATH, reopen PowerShell, then run this script again.'
}

if ((Test-Path $nativeActivity) -and (Select-String -Path (Join-Path $androidDir 'app\src\main\AndroidManifest.xml') -Pattern 'AlarmRingActivity' -Quiet)) {
    Write-Host 'Android platform files are already prepared.' -ForegroundColor Green
    exit 0
}

$tempRoot = Join-Path $env:TEMP ('lockedin_flutter_scaffold_' + [guid]::NewGuid().ToString('N'))
$scaffold = Join-Path $tempRoot 'lockedin_scaffold'
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
try {
    Write-Host 'Generating Flutter Android platform scaffold...' -ForegroundColor Cyan
    flutter create --platforms=android --project-name lockedin --org com.lockedin $scaffold
    if ($LASTEXITCODE -ne 0) { throw 'flutter create failed. Run flutter doctor and check the Android toolchain.' }

    if (Test-Path $androidDir) { Remove-Item $androidDir -Recurse -Force }
    New-Item -ItemType Directory -Path $androidDir -Force | Out-Null
    Copy-Item (Join-Path $scaffold 'android\*') $androidDir -Recurse -Force

    $manifestSource = Join-Path $projectRoot 'android_template\AndroidManifest.xml'
    Copy-Item $manifestSource (Join-Path $androidDir 'app\src\main\AndroidManifest.xml') -Force

    $packageDir = Join-Path $androidDir 'app\src\main\kotlin\com\lockedin\lockedin'
    New-Item -ItemType Directory -Path $packageDir -Force | Out-Null
    Get-ChildItem (Join-Path $projectRoot 'android_template\app\src\main\kotlin\com\lockedin\lockedin') -Filter '*.kt' | Copy-Item -Destination $packageDir -Force

    $valuesDir = Join-Path $androidDir 'app\src\main\res\values'
    New-Item -ItemType Directory -Path $valuesDir -Force | Out-Null
    Copy-Item (Join-Path $projectRoot 'android_template\app\src\main\res\values\styles.xml') (Join-Path $valuesDir 'styles.xml') -Force
    Copy-Item (Join-Path $projectRoot 'android_template\app\src\main\res\values\colors.xml') (Join-Path $valuesDir 'colors.xml') -Force

    $drawableDir = Join-Path $androidDir 'app\src\main\res\drawable'
    New-Item -ItemType Directory -Path $drawableDir -Force | Out-Null
    Copy-Item (Join-Path $projectRoot 'android_template\app\src\main\res\drawable\ic_launcher_foreground.png') (Join-Path $drawableDir 'ic_launcher_foreground.png') -Force

    $adaptiveDir = Join-Path $androidDir 'app\src\main\res\mipmap-anydpi-v26'
    New-Item -ItemType Directory -Path $adaptiveDir -Force | Out-Null
    Get-ChildItem (Join-Path $projectRoot 'android_template\app\src\main\res\mipmap-anydpi-v26') -Filter '*.xml' | Copy-Item -Destination $adaptiveDir -Force

    $gradleKts = Join-Path $androidDir 'app\build.gradle.kts'
    if (Test-Path $gradleKts) {
        $gradleText = Get-Content $gradleKts -Raw
        $gradleText = $gradleText -replace 'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 26'
        Set-Content -Path $gradleKts -Value $gradleText -Encoding UTF8
    }
    $gradleGroovy = Join-Path $androidDir 'app\build.gradle'
    if (Test-Path $gradleGroovy) {
        $gradleText = Get-Content $gradleGroovy -Raw
        $gradleText = $gradleText -replace 'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 26'
        Set-Content -Path $gradleGroovy -Value $gradleText -Encoding UTF8
    }

    Write-Host 'Android native alarm files installed.' -ForegroundColor Green
    Write-Host 'Next: run .\build-apk.ps1' -ForegroundColor Green
}
finally {
    if (Test-Path $tempRoot) { Remove-Item $tempRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
