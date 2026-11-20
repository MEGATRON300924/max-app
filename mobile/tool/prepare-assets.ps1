$ErrorActionPreference = "Stop"
$mobileRoot = Split-Path -Parent $PSScriptRoot
$assetDir = Join-Path $mobileRoot "assets"
$encodedAsset = Join-Path $assetDir "max_home.png.base64"
$assetPath = Join-Path $assetDir "max_home.png"

if (-not (Test-Path $encodedAsset)) {
    throw "MAX Home logo source is missing: $encodedAsset"
}

if (-not (Test-Path $assetPath) -or (Get-Item $assetPath).Length -lt 1000) {
    $encoded = (Get-Content -Raw -Path $encodedAsset).Trim()
    [System.IO.File]::WriteAllBytes($assetPath, [Convert]::FromBase64String($encoded))
}

if ((Get-Item $assetPath).Length -lt 1000) {
    throw "Decoded MAX Home logo is unexpectedly small."
}

Write-Host "MAX Home logo prepared." -ForegroundColor Green
