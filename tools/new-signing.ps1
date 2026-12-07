[CmdletBinding()]
param([string]$Repository = "mikerock12/nirwana-dark-forest")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$private = Join-Path $root ".work\signing"
New-Item -ItemType Directory -Force -Path $private | Out-Null
$keystore = Join-Path $private "nirwana-release.keystore"
$protected = Join-Path $private "credentials.dpapi"
if ((Test-Path $keystore) -or (Test-Path $protected)) { throw "Signing identity already exists; refusing to overwrite it" }
Add-Type -AssemblyName System.Security
function New-Secret { [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)) }
$storeSecret = New-Secret
$credentials = @{store = $storeSecret; key = $storeSecret; alias = "nirwana"}
$keytool = (Get-Command keytool -ErrorAction Stop).Source
& $keytool -genkeypair -v -keystore $keystore -alias $credentials.alias -keyalg RSA -keysize 4096 -validity 10000 -storepass $credentials.store -keypass $credentials.key -dname "CN=Nirwana Dark Forest, OU=Smells Like Tech, O=Smells Like Tech, C=BR" | Out-Null
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $keystore)) { throw "Keystore generation failed" }
$json = $credentials | ConvertTo-Json -Compress
$encrypted = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($json), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
[IO.File]::WriteAllBytes($protected, $encrypted)
Write-Host "Release signing identity created outside Git and protected with Windows DPAPI."
