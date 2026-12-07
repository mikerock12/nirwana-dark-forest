[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Package, [string]$Destination = ".work/restored-signing")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$private = Join-Path $root ".work\signing"
Add-Type -AssemblyName System.Security
$key = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes((Join-Path $private "backup-key.dpapi")), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
$bytes = [IO.File]::ReadAllBytes($Package)
if ([Text.Encoding]::ASCII.GetString($bytes[0..3]) -ne "NDF1") { throw "Invalid package" }
$nonce = $bytes[4..15]
$tag = $bytes[16..31]
$ciphertext = $bytes[32..($bytes.Length - 1)]
$plaintext = [byte[]]::new($ciphertext.Length)
$aes = [System.Security.Cryptography.AesGcm]::new($key, 16)
$aes.Decrypt($nonce, $ciphertext, $tag, $plaintext)
$data = [Text.Encoding]::UTF8.GetString($plaintext) | ConvertFrom-Json
$target = Join-Path $root $Destination
New-Item -ItemType Directory -Force -Path $target | Out-Null
$keystore = Join-Path $target "nirwana-release.keystore"
[IO.File]::WriteAllBytes($keystore, [Convert]::FromBase64String($data.keystore))
$keytool = (Get-Command keytool -ErrorAction Stop).Source
& $keytool -list -keystore $keystore -alias $data.alias -storepass $data.store | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Restored keystore validation failed" }
Write-Host "Encrypted backup restored and verified in $target"
