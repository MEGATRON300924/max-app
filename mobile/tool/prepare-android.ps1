$ErrorActionPreference = "Stop"
$mobileRoot = Split-Path -Parent $PSScriptRoot
$wrapperDir = Join-Path $mobileRoot "android\gradle\wrapper"
$encodedJar = Join-Path $wrapperDir "gradle-wrapper.jar.base64"
$jarPath = Join-Path $wrapperDir "gradle-wrapper.jar"

if (-not (Test-Path $encodedJar)) {
    throw "Gradle wrapper source is missing: $encodedJar"
}

$encoded = (Get-Content -Raw -Path $encodedJar).Trim()
[System.IO.File]::WriteAllBytes($jarPath, [Convert]::FromBase64String($encoded))

if ((Get-Item $jarPath).Length -lt 10000) {
    throw "Generated Gradle wrapper JAR is unexpectedly small."
}

Write-Host "Gradle wrapper prepared." -ForegroundColor Green
