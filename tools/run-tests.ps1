[CmdletBinding()]
param([switch]$SkipNetwork)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "godot.ps1")
$reports = Join-Path $root "reports"
New-Item -ItemType Directory -Force -Path $reports | Out-Null
$godot = (Get-Command godot -ErrorAction Stop).Source

function Invoke-Test([string]$Name, [string[]]$Arguments) {
    $log = Join-Path $reports "$Name.log"
    $code = Invoke-Godot -Godot $godot -Arguments $Arguments -Log $log
    $content = Get-Content $log -Raw
    if ($code -ne 0 -or $content -match "SCRIPT ERROR|ERROR:") {
        Write-Host $content
        throw "$Name failed (exit $code). See $log"
    }
    Write-Host "$Name passed"
}

$code = Invoke-Godot -Godot $godot -Arguments @("--headless", "--path", $root, "--import") -Log (Join-Path $reports "import.log")
if ($code -ne 0) { throw "Import failed: $code" }
Invoke-Test "domain" @("--headless", "--path", $root, "--script", "res://tests/domain_qa.gd")
Invoke-Test "integration" @("--headless", "--path", $root, "--fixed-fps", "60", "--verbose", "--script", "res://tests/integration_qa.gd")
Invoke-Test "animation" @("--headless", "--path", $root, "--fixed-fps", "60", "--script", "res://tests/animation_qa.gd")
Invoke-Test "network-protocol" @("--headless", "--path", $root, "--script", "res://tests/network_protocol_qa.gd")
if (-not $SkipNetwork) {
    $work = Join-Path $root ".work\netqa"
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Get-ChildItem $work -File | Where-Object { $_.Extension -in ".txt", ".json" } | Remove-Item -Force
    $hostLog = Join-Path $work "host.log"
    $clientLog = Join-Path $work "client.log"
    $hostProcess = Start-Process $godot -ArgumentList @("--headless", "--path", $root, "--script", "res://tests/network_qa.gd", "--", "--net-host") -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err" -PassThru
    $hostHandle = $hostProcess.Handle
    Start-Sleep -Seconds 2
    $clientProcess = Start-Process $godot -ArgumentList @("--headless", "--path", $root, "--script", "res://tests/network_qa.gd", "--", "--net-client") -RedirectStandardOutput $clientLog -RedirectStandardError "$clientLog.err" -PassThru
    $clientHandle = $clientProcess.Handle
    $clientProcess.WaitForExit()
    $hostProcess.WaitForExit()
    $hostText = (Get-Content $hostLog -Raw) + (Get-Content "$hostLog.err" -Raw)
    $clientText = (Get-Content $clientLog -Raw) + (Get-Content "$clientLog.err" -Raw)
    if ($hostProcess.ExitCode -ne 0 -or $clientProcess.ExitCode -ne 0 -or $hostText -match "SCRIPT ERROR|ERROR:" -or $clientText -match "SCRIPT ERROR|ERROR:") {
        Write-Host $hostText
        Write-Host $clientText
        throw "Network test failed. See $work"
    }
    Write-Host "network passed"
}
python (Join-Path $PSScriptRoot "validate_project.py")
if ($LASTEXITCODE -ne 0) { throw "Validation failed" }
