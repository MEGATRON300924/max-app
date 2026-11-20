$ErrorActionPreference = "Stop"

function Invoke-Step {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Command
    )

    Write-Host ""
    Write-Host "==> $Name" -ForegroundColor Cyan
    & $Command
    if ($LASTEXITCODE -ne 0) {
        throw "$Name failed with exit code $LASTEXITCODE."
    }
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter was not found on PATH. Install Flutter and reopen PowerShell."
}
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "Python 3 was not found on PATH. Install Python and reopen PowerShell."
}

Invoke-Step "Generate Android Gradle project" {
    flutter create --platforms=android --org ng.name.maxai --project-name max_chat .
}

Invoke-Step "Validate Android identity and AppAuth callback" {
    python tool/validate_android_project.py
}

Invoke-Step "Validate registered MAX Auth client" {
    python tool/validate_oauth_client.py
}

Invoke-Step "Resolve Flutter dependencies" {
    flutter pub get
}

Invoke-Step "Format Dart source" {
    dart format lib test
}

Invoke-Step "Generate launcher icons" {
    dart run flutter_launcher_icons
}

Invoke-Step "Run static analysis" {
    flutter analyze
}

Invoke-Step "Run tests" {
    flutter test
}

Invoke-Step "Build release APK" {
    flutter build apk --release --dart-define=MAX_AI_ANDROID_CLIENT_ID=max_client_MK-upBUW5g5FTqiI
}

$apk = Join-Path (Get-Location) "build\app\outputs\flutter-apk\app-release.apk"
if (-not (Test-Path $apk)) {
    throw "Build reported success but the APK was not found at $apk"
}

Write-Host ""
Write-Host "BUILD COMPLETE" -ForegroundColor Green
Write-Host "APK: $apk" -ForegroundColor Green
