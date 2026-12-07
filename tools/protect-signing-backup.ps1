[CmdletBinding()]
param([string]$Repository = "mikerock12/nirwana-dark-forest")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$private = Join-Path $root ".work\signing"
. (Join-Path $PSScriptRoot "use-signing.ps1")
Add-Type -AssemblyName System.Security
$payload = @{keystore = [Convert]::ToBase64String([IO.File]::ReadAllBytes($env:NDF_KEYSTORE)); store = $env:NDF_KEYSTORE_PASSWORD; key = $env:NDF_KEY_PASSWORD; alias = $env:NDF_KEY_ALIAS} | ConvertTo-Json -Compress
$key = [Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
$nonce = [Security.Cryptography.RandomNumberGenerator]::GetBytes(12)
$plaintext = [Text.Encoding]::UTF8.GetBytes($payload)
$ciphertext = [byte[]]::new($plaintext.Length)
$tag = [byte[]]::new(16)
$aes = [System.Security.Cryptography.AesGcm]::new($key, 16)
$aes.Encrypt($nonce, $plaintext, $ciphertext, $tag)
$out = Join-Path $root ".work\backup-private"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$package = [Text.Encoding]::ASCII.GetBytes("NDF1") + $nonce + $tag + $ciphertext
[IO.File]::WriteAllBytes((Join-Path $out "nirwana-signing.ndfenc"), $package)
$protectedKey = [Security.Cryptography.ProtectedData]::Protect($key, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
[IO.File]::WriteAllBytes((Join-Path $private "backup-key.dpapi"), $protectedKey)
gh secret set NDF_BACKUP_RECOVERY_KEY --repo $Repository --body ([Convert]::ToBase64String($key))
if ($LASTEXITCODE -ne 0) { throw "Recovery key was not stored in repository secrets" }
Write-Host "Encrypted signing backup created; plaintext credentials and recovery key are not included."
