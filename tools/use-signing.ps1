[CmdletBinding()]
param([string]$Repository = "mikerock12/nirwana-dark-forest")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$private = Join-Path $root ".work\signing"
Add-Type -AssemblyName System.Security
$encrypted = [IO.File]::ReadAllBytes((Join-Path $private "credentials.dpapi"))
$json = [Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($encrypted, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser))
$credentials = $json | ConvertFrom-Json
$env:NDF_KEYSTORE = Join-Path $private "nirwana-release.keystore"
$env:NDF_KEYSTORE_PASSWORD = $credentials.store
$env:NDF_KEY_PASSWORD = $credentials.key
$env:NDF_KEY_ALIAS = $credentials.alias
Write-Host "Android signing loaded for the current process only."
