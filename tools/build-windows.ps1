[CmdletBinding()]
param(
    [string]$Godot = (Get-Command godot -ErrorAction Stop).Source,
    [string]$Output = "dist"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "godot.ps1")
$output = Join-Path $root $Output
$windows = Join-Path $output "Windows"
New-Item -ItemType Directory -Force -Path $windows | Out-Null
$code = Invoke-Godot -Godot $Godot -Arguments @("--headless", "--path", $root, "--import") -Log (Join-Path $output "windows-import.log")
if ($code -ne 0) { throw "Godot import failed: $code" }
$exe = Join-Path $windows "NirwanaDarkForest.exe"
$code = Invoke-Godot -Godot $Godot -Arguments @("--headless", "--path", $root, "--export-release", "Windows Desktop", $exe) -Log (Join-Path $output "windows-export.log")
if ($code -ne 0 -or -not (Test-Path $exe)) { throw "Windows export failed: $code" }
Copy-Item (Join-Path $root "README.md") (Join-Path $windows "README.txt") -Force
Copy-Item (Join-Path $root "docs\THIRD_PARTY_NOTICES.md") (Join-Path $windows "THIRD_PARTY_NOTICES.txt") -Force
$zip = Join-Path $output "NirwanaDarkForest-Windows-x64.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $windows "*") -DestinationPath $zip -CompressionLevel Optimal
$iscc = "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) { $iscc = (Get-Command ISCC.exe -ErrorAction Stop).Source }
& $iscc (Join-Path $PSScriptRoot "installer.iss")
if ($LASTEXITCODE -ne 0) { throw "Installer build failed: $LASTEXITCODE" }
Get-Item $exe, $zip, (Join-Path $output "NirwanaDarkForest-Setup-x64.exe") | Select-Object FullName, Length
