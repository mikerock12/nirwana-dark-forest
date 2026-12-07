$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root "dist"
$files = Get-ChildItem $dist -File | Where-Object { $_.Name -match '\.(exe|zip|apk)$' -and $_.Name -notmatch '-unsigned|QA-' }
$lines = $files | Sort-Object Name | ForEach-Object { "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name }
[IO.File]::WriteAllText((Join-Path $dist "SHA256SUMS.txt"), ($lines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
Get-Content (Join-Path $dist "SHA256SUMS.txt")
