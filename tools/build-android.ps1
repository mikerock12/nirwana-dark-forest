[CmdletBinding()]
param(
    [string]$Godot = (Get-Command godot -ErrorAction Stop).Source,
    [switch]$QA,
    [switch]$SkipSigning
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "godot.ps1")
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$code = Invoke-Godot -Godot $Godot -Arguments @("--headless", "--path", $root, "--import") -Log (Join-Path $dist "android-import.log")
if ($code -ne 0) { throw "Godot import failed: $code" }
$preset = if ($QA) { "Android QA x86_64" } else { "Android" }
$suffix = if ($QA) { "QA-x86_64" } else { "arm64" }
$unsigned = Join-Path $dist "NirwanaDarkForest-Android-$suffix-unsigned.apk"
$code = Invoke-Godot -Godot $Godot -Arguments @("--headless", "--path", $root, "--export-release", $preset, $unsigned) -Log (Join-Path $dist "android-export.log")
if ($code -ne 0 -or -not (Test-Path $unsigned)) { throw "Android export failed: $code" }
if ($SkipSigning) { Get-Item $unsigned; exit 0 }
foreach ($name in "NDF_KEYSTORE", "NDF_KEYSTORE_PASSWORD", "NDF_KEY_ALIAS", "NDF_KEY_PASSWORD") {
    if (-not (Test-Path "Env:$name")) { throw "Missing signing environment: $name" }
}
$sdk = $env:ANDROID_HOME
if (-not $sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
$buildTools = Get-ChildItem (Join-Path $sdk "build-tools") -Directory | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
$apksigner = Join-Path $buildTools.FullName "apksigner.bat"
$apk = Join-Path $dist "NirwanaDarkForest-Android-$suffix.apk"
& $apksigner sign --ks $env:NDF_KEYSTORE --ks-pass env:NDF_KEYSTORE_PASSWORD --key-pass env:NDF_KEY_PASSWORD --ks-key-alias $env:NDF_KEY_ALIAS --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true --out $apk $unsigned
if ($LASTEXITCODE -ne 0) { throw "APK signing failed" }
& $apksigner verify --verbose --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw "APK verification failed" }
Get-Item $apk | Select-Object FullName, Length
