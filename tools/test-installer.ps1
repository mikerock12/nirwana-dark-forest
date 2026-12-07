[CmdletBinding()]
param(
    [string]$Setup = "dist/NirwanaDarkForest-Setup-x64.exe",
    [string]$Portable = "dist/Windows/NirwanaDarkForest.exe"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$setupPath = Join-Path $root $Setup
$target = Join-Path $root (".work\installed-" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
$reports = Join-Path $root "reports"
New-Item -ItemType Directory -Force -Path $reports | Out-Null
$installLog = Join-Path $reports "installer.log"
$process = Start-Process $setupPath -ArgumentList @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/CURRENTUSER", "/DIR=`"$target`"", "/LOG=`"$installLog`"") -Wait -PassThru
if ($process.ExitCode -ne 0) { throw "Installer failed: $($process.ExitCode)" }
$installed = Join-Path $target "NirwanaDarkForest.exe"
$portable = Join-Path $root $Portable
if (-not (Test-Path $installed)) { throw "Installed executable missing" }
$expected = (Get-FileHash $portable -Algorithm SHA256).Hash
$actual = (Get-FileHash $installed -Algorithm SHA256).Hash
if ($actual -ne $expected) { throw "Installed executable hash mismatch" }
$game = Start-Process $installed -ArgumentList @("--headless", "--quit-after", "30") -Wait -PassThru
if ($game.ExitCode -ne 0) { throw "Installed game failed: $($game.ExitCode)" }
$uninstaller = Join-Path $target "unins000.exe"
$uninstall = Start-Process $uninstaller -ArgumentList @("/VERYSILENT", "/NORESTART") -Wait -PassThru
if ($uninstall.ExitCode -ne 0) { throw "Uninstaller failed: $($uninstall.ExitCode)" }
$report = @{installed = $true; hashMatches = $actual; gameExitCode = $game.ExitCode; uninstallExitCode = $uninstall.ExitCode; target = $target}
$report | ConvertTo-Json | Set-Content (Join-Path $reports "installer-result.json") -Encoding utf8
Write-Host "Installer install/run/hash/uninstall passed."
