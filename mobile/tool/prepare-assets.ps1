$ErrorActionPreference = "Stop"
$mobileRoot = Split-Path -Parent $PSScriptRoot
Set-Location $mobileRoot
node tool/prepare-native-assets.mjs
if ($LASTEXITCODE -ne 0) { throw "Native asset preparation failed." }
Write-Host "MAX native assets prepared." -ForegroundColor Green
