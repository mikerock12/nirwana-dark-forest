[CmdletBinding()]
param([string]$Repository = "mikerock12/nirwana-dark-forest")
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "use-signing.ps1")
$base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($env:NDF_KEYSTORE))
gh secret set NDF_KEYSTORE_BASE64 --repo $Repository --body $base64
if ($LASTEXITCODE -ne 0) { throw "Failed to store keystore secret" }
gh secret set NDF_KEYSTORE_PASSWORD --repo $Repository --body $env:NDF_KEYSTORE_PASSWORD
gh secret set NDF_KEY_PASSWORD --repo $Repository --body $env:NDF_KEY_PASSWORD
gh secret set NDF_KEY_ALIAS --repo $Repository --body $env:NDF_KEY_ALIAS
if ($LASTEXITCODE -ne 0) { throw "Failed to store signing secrets" }
Write-Host "Protected signing secrets configured in $Repository."
