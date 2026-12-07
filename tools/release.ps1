[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Version,
    [Parameter(Mandatory=$true)][switch]$ConfirmRelease,
    [string]$PortalRoot = ".work/portal"
)
$ErrorActionPreference = "Stop"
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Semantic version required" }
if (-not $ConfirmRelease) { throw "This routine requires -ConfirmRelease after reviewing the release scope" }
$root = Split-Path -Parent $PSScriptRoot
$godot = (Get-Command godot -ErrorAction Stop).Source

function Invoke-Checked([string]$FilePath, [string[]]$Arguments) {
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$FilePath failed with exit code $LASTEXITCODE" }
}

if (@(git -C $root status --porcelain).Count -gt 0) { throw "Working tree must be clean" }
if (-not (Select-String -Path (Join-Path $root "CHANGELOG.md") -Pattern "\[$Version\]" -Quiet)) { throw "Add the $Version changelog before running the release" }
Invoke-Checked "git" @("-C", $root, "switch", "main")
Invoke-Checked "git" @("-C", $root, "pull", "--ff-only", "origin", "main")
$branch = "release/v$Version"
Invoke-Checked "git" @("-C", $root, "switch", "-c", $branch)
$project = Join-Path $root "project.godot"
$projectText = [IO.File]::ReadAllText($project) -replace 'config/version="[^"]+"', "config/version=`"$Version`""
[IO.File]::WriteAllText($project, $projectText, [Text.UTF8Encoding]::new($false))
$presets = Join-Path $root "export_presets.cfg"
$text = [IO.File]::ReadAllText($presets) -replace 'application/file_version="[^"]+"', "application/file_version=`"${Version}.0`"" -replace 'application/product_version="[^"]+"', "application/product_version=`"${Version}.0`"" -replace 'version/name="[^"]+"', "version/name=`"$Version`""
$currentCode = [regex]::Match($text, 'version/code=(\d+)').Groups[1].Value
if (-not $currentCode) { throw "Android version/code not found" }
$text = $text -replace 'version/code=\d+', "version/code=$([int]$currentCode + 1)"
[IO.File]::WriteAllText($presets, $text, [Text.UTF8Encoding]::new($false))
& (Join-Path $PSScriptRoot "run-tests.ps1")
& (Join-Path $PSScriptRoot "build-windows.ps1") -Godot $godot
. (Join-Path $PSScriptRoot "use-signing.ps1")
& (Join-Path $PSScriptRoot "build-android.ps1") -Godot $godot
& (Join-Path $PSScriptRoot "checksums.ps1")
Invoke-Checked "git" @("-C", $root, "add", "project.godot", "export_presets.cfg", "CHANGELOG.md")
git -C $root diff --cached --quiet
if ($LASTEXITCODE -eq 0) { throw "No release changes to commit" }
Invoke-Checked "git" @("-C", $root, "commit", "-m", "release: prepare version $Version")
Invoke-Checked "git" @("-C", $root, "push", "-u", "origin", $branch)
$pr = (gh pr create --repo mikerock12/nirwana-dark-forest --base main --head $branch --title "Nirwana Dark Forest $Version" --body "Release $Version preparada com testes, builds Windows/Android, checksums e changelog. O merge exige CI aprovado.").Trim()
if ($LASTEXITCODE -ne 0 -or -not $pr) { throw "PR creation failed" }
Invoke-Checked "gh" @("pr", "checks", $pr, "--repo", "mikerock12/nirwana-dark-forest", "--watch", "--interval", "15")
Invoke-Checked "gh" @("pr", "merge", $pr, "--repo", "mikerock12/nirwana-dark-forest", "--merge")
Invoke-Checked "git" @("-C", $root, "switch", "main")
Invoke-Checked "git" @("-C", $root, "pull", "--ff-only", "origin", "main")
$merge = (git -C $root rev-parse HEAD).Trim()
$tag = "v$Version"
Invoke-Checked "git" @("-C", $root, "tag", "-a", $tag, $merge, "-m", "Nirwana: Dark Forest $Version")
Invoke-Checked "git" @("-C", $root, "push", "origin", $tag)
Start-Sleep -Seconds 5
$run = (gh run list --repo mikerock12/nirwana-dark-forest --workflow release.yml --branch $tag --limit 1 --json databaseId --jq '.[0].databaseId').Trim()
if (-not $run) { throw "Release workflow not found" }
Invoke-Checked "gh" @("run", "watch", $run, "--repo", "mikerock12/nirwana-dark-forest", "--exit-status", "--interval", "20")
Invoke-Checked "gh" @("release", "view", $tag, "--repo", "mikerock12/nirwana-dark-forest")

$portal = (Resolve-Path (Join-Path $root $PortalRoot)).Path
Invoke-Checked "git" @("-C", $portal, "fetch", "origin", "main")
Invoke-Checked "git" @("-C", $portal, "switch", "main")
Invoke-Checked "git" @("-C", $portal, "pull", "--ff-only", "origin", "main")
$portalBranch = "release/nirwana-v$Version"
Invoke-Checked "git" @("-C", $portal, "switch", "-c", $portalBranch)
Invoke-Checked "python" @((Join-Path $PSScriptRoot "update_portal.py"), "--root", $portal, "--version", $Version)
Invoke-Checked "npm" @("--prefix", $portal, "run", "verify")
Invoke-Checked "git" @("-C", $portal, "add", "site/games-catalog.mjs", "tests/games.test.mjs")
Invoke-Checked "git" @("-C", $portal, "commit", "-m", "feat(games): publish Nirwana Dark Forest $Version")
Invoke-Checked "git" @("-C", $portal, "push", "-u", "origin", $portalBranch)
$portalPr = (gh pr create --repo mikerock12/softwares-smells-like-tech --base main --head $portalBranch --title "Nirwana Dark Forest $Version" --body "Atualiza o portal para a release $Version validada pelo CI. Verificação local executada com npm run verify.").Trim()
if ($LASTEXITCODE -ne 0 -or -not $portalPr) { throw "Portal PR creation failed" }
Invoke-Checked "gh" @("pr", "checks", $portalPr, "--repo", "mikerock12/softwares-smells-like-tech", "--watch", "--interval", "15")
Invoke-Checked "gh" @("pr", "merge", $portalPr, "--repo", "mikerock12/softwares-smells-like-tech", "--merge")
Invoke-Checked "npm" @("--prefix", $portal, "run", "deploy")
Invoke-Checked "python" @((Join-Path $PSScriptRoot "verify_production.py"), "--version", $Version)
Invoke-Checked "python" @((Join-Path $PSScriptRoot "backup_drive.py"))
Write-Host "Release $Version completed for $merge. Review the generated reports and confirm Drive cloud readback/privacy separately."
