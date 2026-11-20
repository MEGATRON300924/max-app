$ErrorActionPreference = "Stop"
$mobileRoot = Split-Path -Parent $PSScriptRoot
Set-Location $mobileRoot

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw "Node.js 22.13 or newer is required."
}
$nodeVersion = [version](node -p "process.versions.node")
if ($nodeVersion -lt [version]"22.13.0") {
    throw "Node.js 22.13 or newer is required. Found $nodeVersion."
}
if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    throw "Java 17 is required. Install JDK 17 and configure JAVA_HOME."
}

npm install --no-audit --no-fund
if ($LASTEXITCODE -ne 0) { throw "npm dependency installation failed." }

npm run typecheck
if ($LASTEXITCODE -ne 0) { throw "TypeScript typecheck failed." }

npm run lint
if ($LASTEXITCODE -ne 0) { throw "ESLint failed." }

npm test -- --runInBand
if ($LASTEXITCODE -ne 0) { throw "Jest tests failed." }

& "$PSScriptRoot\prepare-android.ps1"
if ($LASTEXITCODE -ne 0) { throw "Gradle wrapper preparation failed." }

& "$PSScriptRoot\prepare-assets.ps1"
if ($LASTEXITCODE -ne 0) { throw "Native asset preparation failed." }

& ".\android\gradlew.bat" -p ".\android" "app:assembleDebug"
if ($LASTEXITCODE -ne 0) { throw "Android debug build failed." }

$apk = Join-Path $mobileRoot "android\app\build\outputs\apk\debug\app-debug.apk"
if (-not (Test-Path $apk)) { throw "Gradle finished without producing the expected APK: $apk" }
Write-Host "Debug APK: $apk" -ForegroundColor Green
